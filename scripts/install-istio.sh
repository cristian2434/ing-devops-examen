#!/usr/bin/env bash
# Instalacion UNICA de Istio en el k3s de la EC2 (ejecutar a mano por SSH).
# Perfil "minimal" + ingress gateway como NodePort 30080, con recursos reducidos
# para una t3.medium. Abrir el puerto 30080 en el Security Group para probarlo.
set -euo pipefail

ISTIO_VERSION="1.24.2"
cd "$HOME"
if [ ! -d "istio-${ISTIO_VERSION}" ]; then
  curl -fsSL https://istio.io/downloadIstio | ISTIO_VERSION="${ISTIO_VERSION}" sh -
fi
ISTIOCTL="$HOME/istio-${ISTIO_VERSION}/bin/istioctl"
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml

sudo -E "$ISTIOCTL" install -y \
  --set profile=minimal \
  --set components.ingressGateways[0].name=istio-ingressgateway \
  --set components.ingressGateways[0].enabled=true \
  --set values.gateways.istio-ingressgateway.type=NodePort \
  --set values.pilot.resources.requests.cpu=100m \
  --set values.pilot.resources.requests.memory=256Mi

K='sudo k3s kubectl'
# Fijar el nodePort del puerto "http2" en 30080
IDX=$($K -n istio-system get svc istio-ingressgateway \
  -o jsonpath='{range .spec.ports[*]}{.name}{"\n"}{end}' | grep -n '^http2$' | cut -d: -f1)
IDX=$((IDX - 1))
$K -n istio-system patch svc istio-ingressgateway --type=json \
  -p="[{\"op\":\"replace\",\"path\":\"/spec/ports/${IDX}/nodePort\",\"value\":30080}]"

$K -n istio-system get pods
echo "Istio instalado. Re-despliega (push a main) para que los pods reciban el sidecar."
