{{/*
Expand the name of the chart.
*/}}
{{- define "sdk.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Create a default fully qualified app name.
We truncate at 63 chars because some Kubernetes name fields are limited to this (by the DNS naming spec).
If release name contains chart name it will be used as a full name.
*/}}
{{- define "sdk.fullname" -}}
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
{{- define "sdk.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Common labels
*/}}
{{- define "sdk.labels" -}}
helm.sh/chart: {{ include "sdk.chart" . }}
{{ include "sdk.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{/*
Selector labels
*/}}
{{- define "sdk.selectorLabels" -}}
app.kubernetes.io/name: {{ include "sdk.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/*
Create the name of the service account to use
*/}}
{{- define "sdk.serviceAccountName" -}}
{{- if .Values.serviceAccount.create }}
{{- default (include "sdk.fullname" .) .Values.serviceAccount.name }}
{{- else }}
{{- default "default" .Values.serviceAccount.name }}
{{- end }}
{{- end }}


{{/*
Ngnix autobuild statefulset sdk path
*/}}
{{- define "nginx.autobuild.sdk.path" -}}
{{- printf "/web/%s/%s/" .Values.autoBuild.gitCloneParam.gitVersion .Values.autoBuild.nginxConfig.extraPath}}
{{- end }}


{{/*
Ngnix deployment sdk path
*/}}
{{- define "nginx.sdk.path" -}}
{{- printf "/web/%s/%s/" .Values.autoBuild.gitCloneParam.gitVersion .Values.autoBuild.nginxConfig.extraPath }}
{{- end }}

{{/* Define the name for hyperswitch sdk host */}}
{{- define "hyperswitch-sdk.host" -}}
{{- printf "%s" .Values.autoBuild.buildParam.envSdkUrl -}}
{{- end -}}

{{/* Define the name for hyperswitch sdk version */}}
{{- define "hyperswitch-sdk.version" -}}
{{- printf "%s" .Values.autoBuild.gitCloneParam.gitVersion -}}
{{- end -}}

{{/* Define the name for hyperswitch sdk subversion */}}
{{- define "hyperswitch-sdk.subversion" -}}
{{- printf "%s" .Values.autoBuild.nginxConfig.extraPath -}}
{{- end -}}

{{- define "sdk.pdbLimits" -}}
{{- $pdb := . -}}
{{- if and (ne $pdb.minAvailable nil) (ne $pdb.maxUnavailable nil) }}
{{- fail "podDisruptionBudget: set only one of minAvailable and maxUnavailable" }}
{{- end }}
{{- if ne $pdb.maxUnavailable nil }}
maxUnavailable: {{ $pdb.maxUnavailable | toJson }}
{{- else if ne $pdb.minAvailable nil }}
minAvailable: {{ $pdb.minAvailable | toJson }}
{{- else }}
minAvailable: "50%"
{{- end }}
{{- end -}}

{{- define "sdk.demoPodSelectorLabels" -}}
app: {{ .Values.sdkDemo.labels.app }}
version: v0o35o4
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end -}}

{{- define "sdk.topologySpreadConstraints" -}}
{{- $multiAz := .root.Values.multiAz | default dict -}}
topologySpreadConstraints:
  - maxSkew: {{ dig "maxSkew" 1 $multiAz }}
    topologyKey: {{ dig "topologyKey" "topology.kubernetes.io/zone" $multiAz | quote }}
    whenUnsatisfiable: {{ dig "whenUnsatisfiable" "ScheduleAnyway" $multiAz | quote }}
    labelSelector:
      matchLabels:
        {{- include .selector .root | nindent 8 }}
{{- end -}}
