#!/usr/bin/env bash
set -euo pipefail

compose="gridlabs-gridpool/docker-compose.yml"
template="gridlabs-gridpool/templates/boot_portal_config.json.template"

for script in gridlabs-gridpool/templates/*.sh; do sh -n "$script"; done
ruby -e 'require "yaml"; YAML.load_file(ARGV[0])' "$compose"
ruby -e 'require "yaml"; YAML.load_file(ARGV[0])' gridlabs-gridpool/umbrel-app.yml

ruby -ryaml -e '
  services = YAML.load_file(ARGV.fetch(0)).fetch("services")
  expected = {"driver" => "json-file", "options" => {"max-size" => "10m", "max-file" => "3"}}
  %w[gridpool sv2].each do |name|
    abort "#{name} is missing the bounded Docker log policy" unless services.fetch(name)["logging"] == expected
  end
' "$compose"
package_version="$(ruby -e 'require "yaml"; puts YAML.load_file(ARGV[0]).fetch("version")' gridlabs-gridpool/umbrel-app.yml)"

references="$(grep -oE 'ghcr\.io/[^ @]+@sha256:[0-9a-f]{64}' "$compose" | sort -u)"
[[ "$(printf '%s\n' "$references" | sed '/^$/d' | wc -l)" -eq 2 ]]
! grep -Eq 'image: .*:sha-' "$compose"

grep -q '"enable_legacy_ui": false' "$template"
grep -q '"enable_admin_api": false' "$template"
grep -q '"trusted_private_dashboard_enabled": true' "$template"
grep -q 'GRIDPOOL_TRUSTED_PRIVATE_DASHBOARD_ENABLED: "true"' "$compose"
grep -q 'GRIDPOOL_NATIVE_SV2_AUTHORITY_PUBLIC_KEY' gridlabs-gridpool/templates/init.sh
grep -q '/shared/sv2-public.env' gridlabs-gridpool/templates/gridpool-entrypoint.sh
grep -q 'GRIDPOOL_NATIVE_SV2_AUTHORITY_PUBLIC_KEY=' "$compose"
grep -q '. /shared/sv2-public.env' "$compose"
grep -q 'native_sv2_authority_public_key' "$template"
grep -q "GRIDPOOL_PACKAGE_VERSION: \"${package_version}\"" "$compose"
! grep -q 'env_file' "$compose"
! grep -Eq '(^|[[:space:]])(8332|28332|28333|34290|5000):' "$compose"
grep -q '34265:34265/tcp' "$compose"
grep -q '5001:5001/udp' "$compose"

for reference in $references; do
  if command -v docker >/dev/null 2>&1; then
    inspection="$(docker buildx imagetools inspect "$reference")"
    grep -q 'linux/amd64' <<<"$inspection"
    grep -q 'linux/arm64' <<<"$inspection"
  fi
done

echo "Umbrel package contract and immutable release inputs verified"
