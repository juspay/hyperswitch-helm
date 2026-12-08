{{- define "hyperswitch.multiAz.topologySpreadConstraints" -}}
{{- $multiAz := .root.Values.multiAz -}}
{{- $component := get ($multiAz.components | default dict) .component | default dict -}}
{{- if and $multiAz.enabled (or (eq .component "router") (eq $component.enabled true)) -}}
topologySpreadConstraints:
  - maxSkew: {{ $multiAz.maxSkew }}
    topologyKey: {{ $multiAz.topologyKey }}
    whenUnsatisfiable: {{ $multiAz.whenUnsatisfiable }}
    labelSelector:
      matchLabels:
        app: {{ .name }}
        app.kubernetes.io/instance: {{ .root.Release.Name }}
{{- end -}}
{{- end -}}

{{- define "hyperswitch.multiAz.pdb" -}}
{{- $shared := .root.Values.multiAz.podDisruptionBudget -}}
{{- $override := .override | default dict -}}
{{- if and (ne $override.minAvailable nil) (ne $override.maxUnavailable nil) -}}
{{- fail (printf "multiAz.components.%s.podDisruptionBudget: set only one of minAvailable and maxUnavailable" .component) -}}
{{- end -}}
apiVersion: policy/v1
kind: PodDisruptionBudget
metadata:
  name: {{ .name }}
  namespace: {{ .namespace }}
  labels:
    {{- include "hyperswitch.labels" .root | nindent 4 }}
    app.kubernetes.io/name: {{ .name }}
    app: {{ .name }}
spec:
  {{- if ne $override.maxUnavailable nil }}
  maxUnavailable: {{ $override.maxUnavailable | toJson }}
  {{- else if ne $override.minAvailable nil }}
  minAvailable: {{ $override.minAvailable | toJson }}
  {{- else if $shared.maxUnavailable }}
  maxUnavailable: {{ $shared.maxUnavailable }}
  {{- else }}
  minAvailable: {{ $shared.minAvailable | default "50%" }}
  {{- end }}
  selector:
    matchLabels:
      {{- if .selector }}
      {{- toYaml .selector | nindent 6 }}
      {{- else }}
      app: {{ .name }}
      app.kubernetes.io/instance: {{ .root.Release.Name }}
      {{- end }}
{{- end -}}
