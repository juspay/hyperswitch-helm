{{- define "perf-console.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{- define "perf-console.fullname" -}}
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

{{- define "perf-console.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{- define "perf-console.labels" -}}
helm.sh/chart: {{ include "perf-console.chart" . }}
app.kubernetes.io/name: {{ include "perf-console.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{- define "perf-console.selectorLabels" -}}
app.kubernetes.io/name: {{ include "perf-console.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/component: console
{{- end }}

{{- define "perf-console.workerSelectorLabels" -}}
app.kubernetes.io/name: {{ include "perf-console.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/component: worker
{{- end }}

{{- define "perf-console.serviceAccountName" -}}
{{- if .Values.serviceAccount.create }}
{{- default (include "perf-console.fullname" .) .Values.serviceAccount.name }}
{{- else }}
{{- default "default" .Values.serviceAccount.name }}
{{- end }}
{{- end }}

{{- define "perf-console.secretName" -}}
{{- default (include "perf-console.fullname" .) .Values.existingSecret }}
{{- end }}

{{- define "perf-console.image" -}}
{{- $repository := required "image.repository is required: build loadtest/console/Dockerfile and push it to your registry" .Values.image.repository -}}
{{- printf "%s:%s" $repository (default .Chart.AppVersion .Values.image.tag) }}
{{- end }}

{{- define "perf-console.workerImage" -}}
{{- $repository := default (printf "%s-worker" (required "image.repository is required" .Values.image.repository)) .Values.workers.repository -}}
{{- printf "%s:%s" $repository (default (default .Chart.AppVersion .Values.image.tag) .Values.workers.tag) }}
{{- end }}

{{/* Namespace of the Hyperswitch install under test */}}
{{- define "perf-console.targetNamespace" -}}
{{- default .Release.Namespace .Values.hyperswitch.namespace }}
{{- end }}

{{- define "perf-console.serviceUrl" -}}
{{- printf "http://%s-%s.%s.svc.cluster.local:80" .root.Values.hyperswitch.releaseName .service (include "perf-console.targetNamespace" .root) }}
{{- end }}

{{- define "perf-console.routerUrl" -}}
{{- default (include "perf-console.serviceUrl" (dict "root" . "service" "hyperswitch-server")) .Values.hyperswitch.routerUrl }}
{{- end }}

{{- define "perf-console.paymentMethodUrl" -}}
{{- default (printf "%s/v2" (include "perf-console.serviceUrl" (dict "root" . "service" "hyperswitch-payment-method-modular-server"))) .Values.hyperswitch.paymentMethodUrl }}
{{- end }}

{{- define "perf-console.superpositionUrl" -}}
{{- default (include "perf-console.serviceUrl" (dict "root" . "service" "superposition")) .Values.hyperswitch.superpositionUrl }}
{{- end }}

{{- define "perf-console.databaseHost" -}}
{{- default (printf "%s-postgresql.%s.svc.cluster.local" .Values.hyperswitch.releaseName (include "perf-console.targetNamespace" .)) .Values.hyperswitch.database.host }}
{{- end }}

{{/* Public origin the browser uses. Login fails when it does not match. */}}
{{- define "perf-console.origin" -}}
{{- if .Values.console.origin }}
{{- .Values.console.origin }}
{{- else if and .Values.ingress.enabled .Values.ingress.host }}
{{- printf "%s://%s" (ternary "https" "http" (not (empty .Values.ingress.tlsSecretName))) .Values.ingress.host }}
{{- else }}
{{- fail "Set console.origin (the URL users open, e.g. http://127.0.0.1:4174 for port-forwarding) or enable the ingress with a host" }}
{{- end }}
{{- end }}

{{- define "perf-console.grafanaEmbedOrigin" -}}
{{- if .Values.console.grafanaEmbedOrigin }}
{{- .Values.console.grafanaEmbedOrigin }}
{{- else if and .Values.ingress.enabled .Values.ingress.grafanaHost }}
{{- printf "%s://%s" (ternary "https" "http" (not (empty .Values.ingress.tlsSecretName))) .Values.ingress.grafanaHost }}
{{- end }}
{{- end }}

{{- define "perf-console.faultNamespaces" -}}
{{- if .Values.faults.kubernetes.namespaces }}
{{- toJson .Values.faults.kubernetes.namespaces }}
{{- else }}
{{- toJson (list (include "perf-console.targetNamespace" .)) }}
{{- end }}
{{- end }}
