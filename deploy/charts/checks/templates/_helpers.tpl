{{- define "checks.labels" -}}
app.kubernetes.io/part-of: local-k8s-platform
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{- define "checks.exporterLabels" -}}
app.kubernetes.io/name: blackbox-exporter
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{- /* Rules file with placeholders filled. Args: (list $ "rules/<file>") */ -}}
{{- define "checks.rules" -}}
{{- $ := index . 0 -}}
{{- $ns := $.Release.Namespace -}}
{{- $.Files.Get (index . 1) | trim | trimPrefix "---" | trim | replace "__NAMESPACE__" $ns | replace "NAMESPACE-" (printf "%s-" $ns) | replace "__RUNBOOKS__" (required "runbooks is required" $.Values.runbooks) -}}
{{- end }}
