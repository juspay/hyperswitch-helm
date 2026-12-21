{{/*
Expand the name of the chart.
*/}}
{{- define "hyperswitch-card-vault.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{- define "hyperswitch-card-vault.secretName" -}}
{{- default (printf "locker-secrets-%s" .Release.Name) .Values.secrets.existingSecret -}}
{{- end }}

{{/*
Create a default fully qualified app name.
We truncate at 63 chars because some Kubernetes name fields are limited to this (by the DNS naming spec).
If release name contains chart name it will be used as a full name.
*/}}
{{- define "hyperswitch-card-vault.fullname" -}}
{{- if .Values.fullnameOverride }}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- $name := default .Chart.Name .Values.nameOverride }}
{{- if contains $name .Release.Name }}
{{- .Release.Name | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" }}
{{- end }}
{{- end }}
{{- end }}

{{/*
Create chart name and version as used by the chart label.
*/}}
{{- define "hyperswitch-card-vault.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Common labels
*/}}
{{- define "hyperswitch-card-vault.labels" -}}
helm.sh/chart: {{ include "hyperswitch-card-vault.chart" . }}
{{ include "hyperswitch-card-vault.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{/*
Selector labels
*/}}
{{- define "hyperswitch-card-vault.selectorLabels" -}}
app.kubernetes.io/name: {{ include "hyperswitch-card-vault.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/*
Service account name
*/}}
{{- define "hyperswitch-card-vault.serviceAccountName" -}}
{{- if .Values.serviceAccount.create }}
{{- default (include "hyperswitch-card-vault.fullname" .) .Values.serviceAccount.name }}
{{- else }}
{{- default "default" .Values.serviceAccount.name }}
{{- end }}
{{- end }}

{{/*
Validation
*/}}
{{- define "validate.locker-psql.config" -}}
{{- if not (or .Values.postgresql.enabled .Values.external.postgresql.enabled) }}
{{- fail "Both postgresql.enabled and external.postgresql.enabled cannot be 'false'" }}
{{- else if and .Values.postgresql.enabled .Values.external.postgresql.enabled }}
{{- fail "Both postgresql.enabled and external.postgresql.enabled cannot be 'true'" }}
{{- end }}
{{- end }}

{{/*
PostgreSQL host
*/}}
{{- define "locker-psql.host" -}}
{{- include "validate.locker-psql.config" . }}
{{- if .Values.postgresql.enabled }}
{{- printf "%s-locker-db" .Release.Name | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- .Values.external.postgresql.config.host | quote }}
{{- end }}
{{- end }}


{{/*
PostgreSQL port
*/}}
{{- define "locker-psql.port" -}}
{{- include "validate.locker-psql.config" . }}
{{- if .Values.postgresql.enabled }}
{{- printf "\"5432\"" }}
{{- else }}
{{- .Values.external.postgresql.config.port | quote }}
{{- end }}
{{- end }}


{{/*
PostgreSQL username
*/}}
{{- define "locker-psql.username" -}}
{{- include "validate.locker-psql.config" . }}
{{- if .Values.postgresql.enabled }}
{{- .Values.postgresql.auth.username | quote }}
{{- else }}
{{- .Values.external.postgresql.config.username | quote }}
{{- end }}
{{- end }}

{{/*
PostgreSQL database name
*/}}
{{- define "locker-psql.name" -}}
{{- include "validate.locker-psql.config" . }}
{{- if .Values.postgresql.enabled }}
{{- .Values.postgresql.auth.database | quote }}
{{- else }}
{{- .Values.external.postgresql.config.database | quote }}
{{- end }}
{{- end }}


{{/*
PostgreSQL password
*/}}
{{- define "locker-psql.password" -}}
{{- include "validate.locker-psql.config" . }}
{{- if .Values.postgresql.enabled }}
{{- required "Missing postgresql.auth.password!" .Values.postgresql.auth.password }}
{{- else }}
{{- .Values.external.postgresql.config.password }}
{{- end }}
{{- end }}

{{/*
LOCKER server host
*/}}
{{- define "locker.server.host" -}}
{{- default "0.0.0.0" .Values.server.host | quote }}
{{- end }}

{{/*
LOCKER server port
*/}}
{{- define "locker.server.port" -}}
{{- default "8080" .Values.server.port | quote }}
{{- end }}

{{- define "locker.external_key_manager.url" -}}
{{- default "http://localhost:5000" .Values.server.external_key_manager.url -}}
{{- end -}}

{{- define "locker.external_key_manager.caCert" -}}
{{- default "" .Values.secrets.external_key_manager.caCert -}}
{{- end -}}

{{- define "locker.apiClient.identity" -}}
{{- default "" .Values.secrets.api_client.identity -}}
{{- end -}}

{{- define "locker.awsKms.keyId" -}}
{{- default "key_id" .Values.server.awsKms.keyId -}}
{{- end -}}

{{- define "locker.awsKms.region" -}}
{{- default "us-east-1" .Values.server.awsKms.region -}}
{{- end -}}

{{/*
Validate backend configuration
*/}}
{{- define "validate.backend" -}}
{{- $validBackends := list "aws_kms" "gcp_kms" "hashi_corp_vault" "local" -}}
{{- if not (has .Values.backend $validBackends) -}}
{{- fail (printf "Invalid backend: %s. Must be one of: %s" .Values.backend (join ", " $validBackends)) -}}
{{- end -}}
{{- if eq .Values.backend "aws_kms" -}}
  {{- if and (not .Values.secrets.existingSecret) (not .Values.secrets.aws.key_id) -}}
    {{- fail "AWS KMS key_id is required when backend is 'aws_kms'" -}}
  {{- end -}}
  {{- if and (not .Values.secrets.existingSecret) (not .Values.secrets.aws.region) -}}
    {{- fail "AWS KMS region is required when backend is 'aws_kms'" -}}
  {{- end -}}
{{- else if eq .Values.backend "gcp_kms" -}}
  {{- if not .Values.secrets.gcp.project_id -}}
    {{- fail "GCP KMS project_id is required when backend is 'gcp_kms'" -}}
  {{- end -}}
  {{- if not .Values.secrets.gcp.key_ring_id -}}
    {{- fail "GCP KMS key_ring_id is required when backend is 'gcp_kms'" -}}
  {{- end -}}
  {{- if not .Values.secrets.gcp.key_id -}}
    {{- fail "GCP KMS key_id is required when backend is 'gcp_kms'" -}}
  {{- end -}}
{{- else if eq .Values.backend "hashi_corp_vault" -}}
  {{- if and (not .Values.secrets.existingSecret) (not .Values.secrets.vault.token) -}}
    {{- fail "HashiCorp Vault token is required when backend is 'hashi_corp_vault'" -}}
  {{- end -}}
  {{- if not .Values.server.vault.url -}}
    {{- fail "HashiCorp Vault URL is required when backend is 'hashi_corp_vault'" -}}
  {{- end -}}
{{- end -}}
{{- end -}}

{{/*
Get secrets management configuration
*/}}
{{- define "locker.secretsManagement" -}}
{{- include "validate.backend" . -}}
{{- if eq .Values.backend "aws_kms" -}}
secrets_manager = "aws_kms"
{{- if not .Values.secrets.existingSecret }}

[secrets_management.aws_kms]
key_id = "{{ .Values.secrets.aws.key_id }}"
region = "{{ .Values.secrets.aws.region }}"
{{- end }}
{{- else if eq .Values.backend "gcp_kms" -}}
secrets_manager = "gcp_kms"

[secrets_management.gcp_kms]
project_id = "{{ .Values.secrets.gcp.project_id }}"
location_id = "{{ .Values.secrets.gcp.location_id }}"
key_ring_id = "{{ .Values.secrets.gcp.key_ring_id }}"
key_id = "{{ .Values.secrets.gcp.key_id }}"
{{- else if eq .Values.backend "hashi_corp_vault" -}}
secrets_manager = "hashi_corp_vault"

[secrets_management.hashi_corp_vault]
url = "{{ .Values.server.vault.url }}"
{{- if not .Values.secrets.existingSecret }}
token = "{{ .Values.secrets.vault.token }}"
{{- end }}
{{- end -}}
{{- end -}}

{{/*
Check if TLS is enabled
*/}}
{{- define "locker.tlsEnabled" -}}
{{- if and .Values.secrets.tls.certificate .Values.secrets.tls.private_key -}}
true
{{- else -}}
false
{{- end -}}
{{- end -}}

{{/*
Check if external key manager mTLS is enabled
*/}}
{{- define "locker.externalKeyManagerMtlsEnabled" -}}
{{- if eq .Values.server.external_key_manager.mode "enabled_with_mtls" -}}
true
{{- else -}}
false
{{- end -}}
{{- end -}}

{{/* Release-scoped labels for the vault's disruption budget and topology spread constraint. */}}
{{- define "hyperswitch-card-vault.podSelectorLabels" -}}
app: hyperswitch-card-vault
{{ include "hyperswitch-card-vault.selectorLabels" . }}
{{- end -}}
