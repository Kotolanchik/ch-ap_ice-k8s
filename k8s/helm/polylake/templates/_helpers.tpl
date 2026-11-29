{{- define "polylake.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{- define "polylake.fullname" -}}
{{- .Values.namespace | default "polylake" -}}
{{- end -}}
