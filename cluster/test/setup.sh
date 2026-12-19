#!/usr/bin/env bash
set -aeuo pipefail

echo "Running setup.sh"

echo "Waiting until provider is healthy..."
${KUBECTL} wait provider.pkg --all --for condition=Healthy --timeout 5m

echo "Waiting for all pods to come online..."
${KUBECTL} -n crossplane-system wait --for=condition=Available deployment --all --timeout=5m

${HELM} repo add harbor https://helm.goharbor.io
${HELM} repo update

# The chart's version doesn't follow Harbor's, so the chart is selected by the
# Harbor release it installs: the newest chart whose appVersion is
# HARBOR_VERSION or, when HARBOR_VERSION is a minor release, a patch release of
# it.
HARBOR_CHART_VERSION=$(${HELM} search repo harbor/harbor --versions --output json | jq -r --arg harbor "${HARBOR_VERSION}" '
  map(select(.name == "harbor/harbor" and (.app_version == $harbor or (.app_version | startswith($harbor + ".")))))
  | max_by(.version | split(".") | map(tonumber))
  | .version // empty')
if [ -z "${HARBOR_CHART_VERSION}" ]; then
  echo "No chart in https://helm.goharbor.io installs Harbor ${HARBOR_VERSION}" >&2
  exit 1
fi

echo "Installing Harbor ${HARBOR_VERSION} via Helm chart ${HARBOR_CHART_VERSION}..."
${HELM} upgrade --install harbor harbor/harbor \
  --version "${HARBOR_CHART_VERSION}" \
  --namespace harbor \
  --create-namespace \
  --set expose.type=clusterIP \
  --set expose.tls.enabled=false \
  --set externalURL=http://harbor.harbor.svc.cluster.local \
  --set harborAdminPassword=Harbor12345 \
  --set persistence.enabled=false \
  --wait \
  --rollback-on-failure \
  --timeout "10m0s"

echo "Creating Harbor provider credentials secret..."
${KUBECTL} -n crossplane-system create secret generic harbor-credentials \
  --from-literal=credentials='{"username":"admin","password":"Harbor12345"}' \
  --dry-run=client -o yaml | ${KUBECTL} apply -f -

echo "Creating a default cluster provider config"
cat <<EOF | ${KUBECTL} apply -f -
apiVersion: harbor.crossplane.io/v1beta1
kind: ProviderConfig
metadata:
  name: default
spec:
  url: http://harbor.harbor.svc.cluster.local
  credentials:
    source: Secret
    secretRef:
      name: harbor-credentials
      namespace: crossplane-system
      key: credentials
EOF

echo "Creating a default cluster provider config (v2-style)..."
cat <<EOF | ${KUBECTL} apply -f -
apiVersion: harbor.m.crossplane.io/v1beta1
kind: ClusterProviderConfig
metadata:
  name: default
spec:
  url: http://harbor.harbor.svc.cluster.local
  credentials:
    source: Secret
    secretRef:
      name: harbor-credentials
      namespace: crossplane-system
      key: credentials
EOF

${KUBECTL} wait provider.pkg --all --for condition=Healthy --timeout 5m
${KUBECTL} -n crossplane-system wait --for=condition=Available deployment --all --timeout=5m
