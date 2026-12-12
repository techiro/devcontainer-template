#!/usr/bin/env bash
set -euo pipefail
repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

apply_template() {
  python3 -I - "$repo_root/src/flutter" "$1" <<'PYTHON'
import json
from pathlib import Path
import sys

source, project = map(Path, sys.argv[1:])
target = project / ".devcontainer"
if not project.is_dir():
    sys.exit(f"Project directory does not exist: {project}")
for path in (target, project / ".devcontainer.json"):
    if path.exists() or path.is_symlink():
        sys.exit(f"Existing configuration: {path}. Apply to an empty directory and merge manually.")

metadata = json.loads((source / "devcontainer-template.json").read_text())
template = source / ".devcontainer"
config = (template / "devcontainer.json").read_text()
for name, option in metadata["options"].items():
    config = config.replace("${templateOption:" + name + "}", option["default"])
if "${templateOption:" in config or json.loads(config)["build"]["dockerfile"] != "Dockerfile":
    sys.exit("Invalid Flutter template configuration")
if (source / "Dockerfile").exists():
    sys.exit("Template would replace the project Dockerfile")

files = {name: (template / name).read_bytes()
         for name in ("Dockerfile", "chromium-seccomp.json", "LICENSE.seccomp")}
target.mkdir()
for name, data in files.items():
    (target / name).write_bytes(data)
(target / "devcontainer.json").write_text(config)
print(f"Installed Flutter configuration in {target}")
PYTHON
}

if (( $# )); then
  if [[ $# != 2 || $1 != --apply-only || -z $2 ]]; then
    echo "Usage: bash $0 [--apply-only PROJECT_DIRECTORY]" >&2
    exit 2
  fi
  apply_template "$2"
  exit
fi

cache_root="${XDG_CACHE_HOME:-$HOME/.cache}/devcontainer-template"
mkdir -p "$cache_root"
sample="$(mktemp -d "$cache_root/flutter.XXXXXX")"
reports="${SECURITY_REPORT_DIR:-$sample/security-reports}"
mkdir -p "$reports"
printf 'Smoke workspace: %s\n' "$sample"
pub_volume=
existing_pub_volumes="$(docker volume ls --filter 'name=flutter-pub-' --format '{{.Name}}')"
mounted_pub_volume() {
  docker inspect --format '{{range .Mounts}}{{if and (eq .Type "volume") (eq .Destination "/home/vscode/.pub-cache")}}{{.Name}}{{end}}{{end}}' "$1"
}
cleanup() {
  while IFS= read -r container_id; do
    [ -n "$container_id" ] || continue
    if [ -z "$pub_volume" ]; then
      pub_volume="$(mounted_pub_volume "$container_id")" || true
    fi
    docker rm -f "$container_id" >/dev/null || true
  done < <(docker ps -aq --filter "label=devcontainer.local_folder=$sample")
  if [[ "$pub_volume" == flutter-pub-* ]] && ! grep -Fxq -- "$pub_volume" <<<"$existing_pub_volumes"; then
    docker volume rm "$pub_volume" >/dev/null
  fi
}
trap cleanup EXIT
printf 'FROM scratch\n' > "$sample/Dockerfile"
apply_template "$sample"
if [[ "$OSTYPE" == linux* ]]; then
  FLUTTER_DEVCONTAINER_UID="$(id -u)"
  FLUTTER_DEVCONTAINER_GID="$(id -g)"
  export FLUTTER_DEVCONTAINER_UID FLUTTER_DEVCONTAINER_GID
fi
devcontainer up --workspace-folder "$sample"
container_id="$(docker ps -q --filter "label=devcontainer.local_folder=$sample")"
source_image="$(docker inspect --format '{{.Config.Image}}' "$container_id")"
scan_ref="flutter-template-security:${container_id:0:12}"
docker image tag "$source_image" "$scan_ref"
docker image inspect --format '{{.Id}}' "$scan_ref" > "$reports/image-id.txt"
printf '%s\n' "$scan_ref" > "$reports/image-ref.txt"
devcontainer exec --workspace-folder "$sample" flutter --version --machine > "$reports/sdk-version.json"
pub_volume="$(mounted_pub_volume "$container_id")"
if [[ "$pub_volume" != flutter-pub-* ]] || grep -Fxq -- "$pub_volume" <<<"$existing_pub_volumes"; then
  echo "Expected a new pub cache for the smoke workspace" >&2
  exit 1
fi
# Expand these variables inside the container, not on the runner.
# shellcheck disable=SC2016
devcontainer exec --workspace-folder "$sample" bash -c '
  set -euo pipefail
  test "$(id -un)" = vscode
  test -w "$FLUTTER_ROOT"
  test -w "$PUB_CACHE"
  if sudo -n true >/dev/null 2>&1; then
    echo "Unexpected passwordless sudo" >&2
    exit 1
  fi
  test -u /usr/lib/chromium/chrome-sandbox
  dpkg --compare-versions "$(dpkg-query -W -f="\${Version}" ca-certificates)" ge "20250419~deb12u2"
  openssl crl2pkcs7 -nocrl -certfile /etc/ssl/certs/ca-certificates.crt |
    openssl pkcs7 -print_certs -noout > /tmp/trusted-roots.txt
  if grep -E "emSign ECC Root CA - G3|AAA Certificate Services" /tmp/trusted-roots.txt; then
    echo "Distrusted CA remains in the active trust bundle" >&2
    exit 1
  fi
  "$CHROME_EXECUTABLE" --no-sandbox --headless=new --disable-dev-shm-usage \
    --allow-chrome-scheme-url --dump-dom chrome://sandbox > /tmp/chromium-sandbox.html
  python3 -c '\''import re; s=re.sub("<[^>]+>", " ", open("/tmp/chromium-sandbox.html").read()); s=" ".join(s.split()); required=["PID namespaces Yes", "Network namespaces Yes", "Seccomp-BPF sandbox Yes", "adequately sandboxed"]; assert all(token in s for token in required), s'\''
  flutter create --platforms=web,linux --project-name=template_smoke .
  flutter analyze --fatal-infos
  flutter test
  flutter test --platform chrome
  flutter build web
  flutter build linux
  touch "$PUB_CACHE/.smoke-before-rebuild"
  rm .dart_tool/package_config.json
'
# Reopening an existing Flutter project must also run pub get successfully.
devcontainer up --workspace-folder "$sample" --remove-existing-container
# shellcheck disable=SC2016
devcontainer exec --workspace-folder "$sample" bash -c '
  set -euo pipefail
  test "$(id -un)" = vscode
  test -f .dart_tool/package_config.json
  test -f "$PUB_CACHE/.smoke-before-rebuild"
  touch "$PUB_CACHE/.smoke-after-rebuild"
  flutter pub get --offline
'
test "$(cat "$sample/Dockerfile")" = 'FROM scratch'
printf 'Flutter template smoke test passed.\n'
