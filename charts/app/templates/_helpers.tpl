{{/* One app per release: the release name is the app name unless overridden. */}}
{{- define "app.fullname" -}}
{{- default .Release.Name .Values.fullnameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{- define "app.name" -}}
{{- default (include "app.fullname" .) .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{- define "app.selectorLabels" -}}
app.kubernetes.io/name: {{ include "app.fullname" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{- define "app.labels" -}}
{{ include "app.selectorLabels" . }}
app.kubernetes.io/version: {{ include "app.version" . | quote }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
helm.sh/chart: {{ printf "%s-%s" .Chart.Name .Chart.Version }}
{{- end }}

{{- define "app.version" -}}
{{- .Values.image.tag | default .Chart.AppVersion }}
{{- end }}

{{- define "app.image" -}}
{{- required "image.repository is required" .Values.image.repository }}:{{ include "app.version" . }}
{{- end }}

{{- define "app.serviceAccountName" -}}
{{- if .Values.serviceAccount.create }}
{{- default (include "app.fullname" .) .Values.serviceAccount.name }}
{{- else }}
{{- default "default" .Values.serviceAccount.name }}
{{- end }}
{{- end }}

{{/* True when metrics are served on a separate port. */}}
{{- define "app.separateMetricsPort" -}}
{{- if and .Values.metrics.enabled .Values.metrics.port (ne (int .Values.metrics.port) (int .Values.containerPort)) }}true{{ end }}
{{- end }}

{{/* PromQL label matcher selecting this release's series. */}}
{{- define "app.promSelector" -}}
namespace="{{ .Release.Namespace }}", service="{{ include "app.fullname" . }}"
{{- end }}
