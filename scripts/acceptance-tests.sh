#!/usr/bin/env bash
# Pruebas de aceptacion del microservicio desplegado.
# Se ejecutan EN la EC2 contra el Service (localhost:8081) y, si existe, tambien
# a traves del ingress gateway de Istio (localhost:30080). Solo hacen lecturas
# o peticiones invalidas: nunca crean ni borran datos.
# Sale con codigo 1 si cualquier prueba falla (el pipeline revierte el despliegue).
set -uo pipefail

BASE="${BASE_URL:-http://localhost:8081}"
FAILS=0

check() { # nombre, esperado, obtenido
  if [ "$2" = "$3" ]; then echo "[ OK  ] $1"; else echo "[FALLA] $1 (esperado: $2, obtenido: $3)"; FAILS=$((FAILS + 1)); fi
}
code() { curl -s -o /dev/null -m "${CURL_TIMEOUT:-45}" -w '%{http_code}' "$@"; }
retry_code() { # reintenta mientras el pod termina de arrancar
  local c; for _ in 1 2 3 4 5 6; do c=$(code "$@"); [ "$c" != "000" ] && break; sleep 5; done; echo "$c"
}

echo "== Pruebas de aceptacion contra ${BASE} =="

check "AC01 GET /api/health responde 200" 200 "$(retry_code "${BASE}/api/health")"
BODY=$(curl -s -m "${CURL_TIMEOUT:-45}" "${BASE}/api/health")
check "AC02 /api/health informa status UP" 1 "$(echo "$BODY" | grep -c '"status":"UP"')"
check "AC03 /actuator/health (incluye base Oracle) responde 200" 200 "$(retry_code "${BASE}/actuator/health")"
check "AC04 GET /students responde 200" 200 "$(code "${BASE}/students")"
LIST=$(curl -s -m "${CURL_TIMEOUT:-45}" "${BASE}/students")
check "AC05 GET /students devuelve una lista JSON" "[" "${LIST:0:1}"
check "AC06 GET /students/search?name=a responde 200" 200 "$(code "${BASE}/students/search?name=a")"
check "AC07 POST /students con nombre invalido responde 400" 400 \
  "$(code -X POST -H 'Content-Type: application/json' -d '{"name":"123"}' "${BASE}/students")"
check "AC08 /actuator/prometheus expone metricas" 200 "$(code "${BASE}/actuator/prometheus")"

# Camino a traves de la malla Istio (solo si el ingress gateway responde)
if [ "$(code http://localhost:30080/api/health)" != "000" ]; then
  check "AC09 /api/health via Istio ingress gateway responde 200" 200 "$(code http://localhost:30080/api/health)"
else
  echo "[ -- ] AC09 omitida: Istio ingress gateway no disponible en :30080"
fi

echo
if [ "$FAILS" -gt 0 ]; then echo "Resultado: ${FAILS} prueba(s) de aceptacion fallida(s)."; exit 1; fi
echo "Resultado: todas las pruebas de aceptacion pasaron."
