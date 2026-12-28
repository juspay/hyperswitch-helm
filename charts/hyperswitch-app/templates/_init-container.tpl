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


{{/* Check the same Redis connection settings used by the workload. */}}
{{- define "redis.initContainer.check.ready" -}}
{{- $root := .root -}}
{{- $redis := default dict .redis -}}
{{- $check := $root.Values.redisMiscConfig.checkRedisIsUp.initContainer -}}
{{- $password := $redis.primary_password | default dict -}}
- name: check-redis
  image: "{{ $root.Values.global.imageRegistry | default $check.imageRegistry }}/{{ $check.image }}"
  imagePullPolicy: IfNotPresent
  command: [ "/bin/sh", "-c" ]
  env:
    - name: REDIS_HOST
      value: {{ include "redis.host" $root | quote }}
    - name: REDIS_PORT
      value: {{ include "redis.port" $root | quote }}
    {{- with $redis.username }}
    - name: REDIS_USER
      value: {{ . | quote }}
    {{- end }}
    {{- if and (kindIs "map" $password) $password._secretRef }}
    - name: REDISCLI_AUTH
      valueFrom:
        secretKeyRef:
          name: {{ tpl $password._secretRef.name $root | quote }}
          key: {{ tpl $password._secretRef.key $root | quote }}
    {{- else if and (not .drainer) (kindIs "map" $password) $password._secret (not $root.Values.disableInternalSecrets) }}
    - name: REDISCLI_AUTH
      valueFrom:
        secretKeyRef:
          name: {{ $root.Release.Name }}-hyperswitch-secrets
          key: ROUTER__REDIS__PRIMARY_PASSWORD
    {{- else if and $root.Values.redis.enabled $root.Values.redis.auth.enabled }}
    - name: REDISCLI_AUTH
      valueFrom:
        secretKeyRef:
          name: {{ include "redis.secretName" $root.Subcharts.redis | quote }}
          key: {{ include "redis.secretPasswordKey" $root.Subcharts.redis | quote }}
    {{- end }}
  #language=sh
  args:
  - |-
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
