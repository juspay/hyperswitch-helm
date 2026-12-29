{{/*Ensure postgres database is up and running */}}
{{- define "postgresql.initContainer.check.ready" -}}
- name: check-postgres
  {{- $registry := .Values.global.imageRegistry | default .Values.initDB.checkPGisUp.imageRegistry }}
  image: "{{ $registry }}/{{ .Values.initDB.checkPGisUp.image }}"
  imagePullPolicy: IfNotPresent
  command: [ "/bin/sh", "-c" ]
  #language=sh
  args:
  - >
    MAX_ATTEMPTS={{ .Values.initDB.checkPGisUp.maxAttempt }};
    SLEEP_SECONDS=5;
    attempt=0;
    while ! pg_isready -U {{ include "postgresql.username" . }} -d {{ include "postgresql.database" . }} -h {{ include "postgresql.host" . }} -p 5432; do
      if [ $attempt -ge $MAX_ATTEMPTS ]; then
        echo "PostgreSQL did not become ready in time";
        exit 1;
      fi;
      attempt=$((attempt+1));
      echo "Waiting for PostgreSQL to be ready... Attempt: $attempt";
      sleep $SLEEP_SECONDS;
    done;
    echo "PostgreSQL is ready.";
{{- end -}}

{{/* Wait for callback initialization before the router can cache a missing policy. */}}
{{- define "postgresql.initContainer.check.callbackPolicy" -}}
- name: check-payment-callback
  {{- $registry := .Values.global.imageRegistry | default .Values.initDB.checkPGisUp.imageRegistry }}
  image: "{{ $registry }}/{{ .Values.initDB.checkPGisUp.image }}"
  imagePullPolicy: IfNotPresent
  command: ["/bin/sh", "-c"]
  args:
    - |-
      set -eu
      attempt=0
      until [ "$(psql -Atc "SELECT 1 FROM configs WHERE key = 'payment_callback'" 2>/dev/null)" = "1" ]; do
        if [ "$attempt" -ge "{{ .Values.initDB.checkPGisUp.maxAttempt }}" ]; then
          echo "Payment callback policy was not initialized in time"
          exit 1
        fi
        attempt=$((attempt+1))
        echo "Waiting for the database migration hook to initialize payment_callback..."
        sleep 5
      done
  env:
    - name: PGHOST
      value: {{ include "postgresql.host" . | quote }}
    - name: PGDATABASE
      value: {{ include "postgresql.database" . | quote }}
    - name: PGUSER
      value: {{ include "postgresql.username" . | quote }}
    - name: PGCONNECT_TIMEOUT
      value: "5"
    - name: PGPASSWORD
      valueFrom:
        secretKeyRef:
          name: {{ include "postgresql.master.plainPassword.secret" . }}
          key: {{ include "postgresql.master.plainPassword.key" . }}
{{- end -}}


{{/* The drainer inherits the router's secret manager via a ConfigMap by default. */}}
{{- define "redis.initContainer.useKms" -}}
{{- $manager := (.configs.secrets_management | default dict).secrets_manager -}}
{{- if and .drainer (kindIs "map" $manager) $manager._configRef (eq $manager._configRef.key "ROUTER__SECRETS_MANAGEMENT__SECRETS_MANAGER") -}}
  {{- $manager = (.root.Values.server.configs.secrets_management | default dict).secrets_manager -}}
{{- end -}}
{{- if and .root.Values.redisMiscConfig.checkRedisIsUp.initContainer.enable (.configs.redis | default dict).primary_password (eq (toString $manager) "aws_kms") -}}
true
{{- end -}}
{{- end -}}

{{- define "redis.initContainer.volume" -}}
{{- if include "redis.initContainer.useKms" . }}
- name: redis-check-auth
  emptyDir:
    medium: Memory
    sizeLimit: 1Mi
{{- end }}
{{- end -}}

{{/* Only the two init containers share this tmpfs. Use the same uid for the mode 0600 file. */}}
{{- define "redis.initContainer.authMount" -}}
securityContext:
  runAsNonRoot: true
  runAsUser: 1001
  allowPrivilegeEscalation: false
  readOnlyRootFilesystem: true
  capabilities:
    drop: ["ALL"]
volumeMounts:
  - name: redis-check-auth
    mountPath: /run/redis-check
{{- end -}}

{{- define "redis.initContainer.passwordRef" -}}
{{- $root := .root -}}
{{- $password := (.configs.redis | default dict).primary_password | default dict -}}
{{- if and (kindIs "map" $password) $password._secretRef -}}
name: {{ tpl $password._secretRef.name $root | quote }}
key: {{ tpl $password._secretRef.key $root | quote }}
{{- else if and (not .drainer) (kindIs "map" $password) $password._secret (not $root.Values.disableInternalSecrets) -}}
name: {{ $root.Release.Name }}-hyperswitch-secrets
key: ROUTER__REDIS__PRIMARY_PASSWORD
{{- else if $password -}}
{{- fail "The Redis startup check requires primary_password from a Kubernetes Secret. Use _secretRef." -}}
{{- else if and $root.Values.redis.enabled $root.Values.redis.auth.enabled -}}
name: {{ include "redis.secretName" $root.Subcharts.redis | quote }}
key: {{ include "redis.secretPasswordKey" $root.Subcharts.redis | quote }}
{{- end -}}
{{- end -}}

{{/* Check the same Redis connection settings used by the workload. */}}
{{- define "redis.initContainer.check.ready" -}}
{{- $root := .root -}}
{{- $redis := .configs.redis | default dict -}}
{{- $check := $root.Values.redisMiscConfig.checkRedisIsUp.initContainer -}}
{{- $ref := include "redis.initContainer.passwordRef" . -}}
{{- $kms := include "redis.initContainer.useKms" . -}}
{{- if and $redis.username (not $ref) -}}
  {{- fail "Redis username requires a password Secret" -}}
{{- end -}}
{{- if $kms -}}
{{- if ne (toString $redis.tls_enabled) "true" -}}
  {{- fail "Enable Redis TLS before using an AWS KMS-encrypted Redis password" -}}
{{- end -}}
{{- $settings := .configs.secrets_management.aws_kms | default dict -}}
{{- $cli := $root.Values.redisPasswordDecryption -}}
- name: decrypt-redis-password
  image: "{{ $root.Values.global.imageRegistry | default $cli.imageRegistry }}/{{ $cli.image }}"
  imagePullPolicy: IfNotPresent
  {{- include "redis.initContainer.authMount" . | nindent 2 }}
  env:
    - name: REDIS_CIPHERTEXT
      valueFrom:
        secretKeyRef:
          {{- $ref | nindent 10 }}
    - name: AWS_EC2_METADATA_DISABLED
      value: "true"
    {{- range $field := list "region" "key_id" }}
    {{- $value := required (printf "Missing secrets_management.aws_kms.%s for Redis" $field) (get $settings $field) }}
    - name: KMS_{{ $field | upper }}
      {{- if kindIs "map" $value }}
      valueFrom:
        configMapKeyRef:
          name: {{ tpl $value._configRef.name $root | quote }}
          key: {{ tpl $value._configRef.key $root | quote }}
      {{- else }}
      value: {{ $value | quote }}
      {{- end }}
    {{- end }}
  command: ["/bin/sh", "-ec"]
  args:
    - |-
      umask 077
      # The AWS CLI caches temporary web identity credentials under HOME.
      export HOME=/run/redis-check
      trap 'rm -rf /run/redis-check/.aws' EXIT
      printf '%s' "$REDIS_CIPHERTEXT" | aws kms decrypt \
        --region "$KMS_REGION" --key-id "$KMS_KEY_ID" \
        --ciphertext-blob file:///dev/stdin --cli-binary-format base64 \
        --query Plaintext --output text --no-cli-pager \
        > /run/redis-check/password.b64 2>/dev/null || {
          echo "KMS could not decrypt the Redis password" >&2
          exit 1
        }
{{ end -}}
- name: check-redis
  image: "{{ $root.Values.global.imageRegistry | default $check.imageRegistry }}/{{ $check.image }}"
  imagePullPolicy: IfNotPresent
  command: [ "/bin/sh", "-c" ]
  {{- if $kms }}
  {{- include "redis.initContainer.authMount" . | nindent 2 }}
  {{- end }}
  env:
    - name: REDIS_HOST
      value: {{ include "redis.host" $root | quote }}
    - name: REDIS_PORT
      value: {{ include "redis.port" $root | quote }}
    {{- with $redis.username }}
    - name: REDIS_USER
      value: {{ . | quote }}
    {{- end }}
    {{- if and $ref (not $kms) }}
    - name: REDISCLI_AUTH
      valueFrom:
        secretKeyRef:
          {{- $ref | nindent 10 }}
    {{- end }}
  #language=sh
  args:
  - |-
    {{- if $kms }}
    REDISCLI_AUTH=$(base64 -d /run/redis-check/password.b64) || exit 1
    export REDISCLI_AUTH
    {{- end }}
    {{- if $ref }}
    [ -n "$REDISCLI_AUTH" ] || { echo "Redis password is empty" >&2; exit 1; }
    {{- end }}
    set -- --raw -h "$REDIS_HOST" -p "$REDIS_PORT"
    {{- if eq (toString $redis.tls_enabled) "true" }}
    set -- "$@" --tls --sni "$REDIS_HOST"
    {{- end }}
    {{- if $redis.username }}
    set -- "$@" --user "$REDIS_USER"
    {{- end }}
    attempt=0
    # redis-cli can exit successfully on NOAUTH or print an AUTH error before PONG.
    until reply=$(redis-cli "$@" PING 2>&1) && [ "$reply" = "PONG" ]; do
      if [ "$attempt" -ge {{ $check.maxAttempt | int }} ]; then
        echo "Redis did not become ready in time"
        exit 1
      fi
      attempt=$((attempt+1))
      echo "Waiting for Redis to be ready... Attempt: $attempt"
      sleep 5
    done
    {{- if $kms }}
    rm -f /run/redis-check/password.b64 || exit 1
    {{- end }}
    echo "Redis is ready."
{{- end -}}

{{/* Ensure ClickHouse is up and running */}}
{{- define "clickhouse.initContainer.check.ready" -}}
- name: check-clickhouse
  {{- $registry := .Values.global.imageRegistry | default .Values.initCH.checkCHisUp.imageRegistry }}
  image: "{{ $registry }}/{{ .Values.initCH.checkCHisUp.image }}"
  imagePullPolicy: IfNotPresent
  command: [ "/bin/sh", "-c" ]
  #language=sh
  env:
    - name: CLICKHOUSE_ADMIN_PASSWORD
      valueFrom:
        secretKeyRef:
          name: clickhouse
          key: admin-password
  args:
  - >
    MAX_ATTEMPTS={{ .Values.initCH.checkCHisUp.maxAttempt }};
    SLEEP_SECONDS=5;
    attempt=0;
    while ! clickhouse-client --host={{ include "clickhouse.host" . }} \
                              --port=9000 \
                              --user={{ .Values.clickhouse.auth.username }} \
                              --password=$CLICKHOUSE_ADMIN_PASSWORD \
                              --query="SELECT 1"; do
      if [ $attempt -ge $MAX_ATTEMPTS ]; then
        echo "ClickHouse did not become ready in time";
        exit 1;
      fi;
      attempt=$((attempt+1));
      echo "Waiting for ClickHouse to be ready... Attempt: $attempt";
      sleep $SLEEP_SECONDS;
    done;
    echo "ClickHouse is ready.";
{{- end -}}
