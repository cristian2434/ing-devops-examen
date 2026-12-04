#!/usr/bin/env bash
# Se ejecuta EN la EC2. Lee las metricas del sidecar Envoy de cada pod de bdget
# (istio_requests_total) y las publica en CloudWatch (namespace Bdget/Istio).
# Si Istio no esta instalado (pods sin istio-proxy), termina sin error.
set -uo pipefail
K='sudo k3s kubectl'
REGION="us-east-1"

PODS=$($K get pods -n bdget -l app=bdget -o jsonpath='{.items[*].metadata.name}')
TOTAL=0; ERR5=0; N=0
for POD in $PODS; do
  STATS=$($K exec -n bdget "$POD" -c istio-proxy -- pilot-agent request GET stats/prometheus 2>/dev/null) || continue
  N=$((N + 1))
  T=$(echo "$STATS" | awk '/^istio_requests_total\{/ && /reporter="destination"/ {s+=$NF} END{printf "%d", s}')
  E=$(echo "$STATS" | awk '/^istio_requests_total\{/ && /reporter="destination"/ && /response_code="5/ {s+=$NF} END{printf "%d", s}')
  TOTAL=$((TOTAL + T)); ERR5=$((ERR5 + E))
done

if [ "$N" -eq 0 ]; then
  echo "Sin sidecars de Istio en los pods: no hay metricas de malla que publicar."
  exit 0
fi

echo "Pods con sidecar: ${N} | solicitudes: ${TOTAL} | errores 5xx: ${ERR5}"
aws cloudwatch put-metric-data --region "$REGION" --namespace Bdget/Istio \
  --metric-data \
    "MetricName=RequestsTotal,Value=${TOTAL},Unit=Count" \
    "MetricName=Requests5xx,Value=${ERR5},Unit=Count" \
    "MetricName=PodsReporting,Value=${N},Unit=Count"
