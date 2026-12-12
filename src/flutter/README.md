# Flutter for Dev Containers

Flutter 3.50.3 with bundled Dart 3.14.3, Chromium and Linux build tools on
Debian Bookworm. Runs as `vscode` on `linux/amd64` and `linux/arm64`.

## Apply to an existing project

[Install from a checkout](../../README.md#add-flutter-to-a-project) to use the
current source with Bash and Python 3. The installer and CI use the same
[template defaults](devcontainer-template.json).

**From GHCR**, use Node.js 20+ and npx after version 2.1.1 is published.
This is an OCI template that builds its included Dockerfile. Older releases
on the floating `:2` tag can overwrite a project's root Dockerfile.
Apply the exact tag in an empty directory first.

```sh
staging=$(mktemp -d)
npx --yes @devcontainers/cli@0.90.0 templates apply \
  --workspace-folder "$staging" \
  --template-id ghcr.io/techiro/devcontainer-template/flutter:2.1.1
```

Copy `$staging/.devcontainer/` to your project or merge with existing settings.
If the tag is unavailable, use the checkout. Start Docker, open the project
with the VS Code [Dev Containers extension](https://marketplace.visualstudio.com/items?itemName=ms-vscode-remote.remote-containers)
and run **Dev Containers: Reopen in Container**. For Codespaces, commit the
configuration first. A root `pubspec.yaml` triggers `flutter pub get` on creation.

## Start a new application

In the container terminal, choose the command for your workspace.

- **Empty project** — `flutter create --platforms=web,linux --project-name=my_app .`
- **Template repository** — `flutter create --platforms=web,linux examples/flutter_sample`,
  then open `examples/flutter_sample` via **File: Open Folder** in the connected window.

Run `flutter analyze` and `flutter test` in the folder containing `pubspec.yaml`.
Keep your source in the mounted workspace so it survives rebuilds.

## Run and debug

Open the folder containing `lib/main.dart`. Choose a configuration in
**Run and Debug** and press **F5**. Both come from container settings,
so your project's `.vscode/launch.json` stays intact.

| Goal | Configuration | Where to look |
|---|---|---|
| Interact with the app | Flutter Web (browser preview) | Open port **3000** from **Ports** in your host browser. Keep it private in Codespaces. |
| Hit Dart breakpoints | Flutter Web (headless Chrome) | Set a breakpoint in `lib/main.dart`. The debugger connects to Chromium inside the container. |

The host preview is a separate session with [limited debugging](https://docs.flutter.dev/platform-integration/web/setup).
To preview from a terminal, run `flutter run -d web-server --web-hostname=0.0.0.0 --web-port=3000`.
For widget tests, click **Debug** above a test in `test/widget_test.dart`.

## SDK selection and updates

The Dockerfile installs the [official SDK](https://github.com/flutter/flutter)
in `/home/vscode/flutter`. To change versions, use an upstream tag or `stable`.

- During registry installation, append `--template-args '{"flutterVersion":"stable"}'`.
- After installation, edit `build.args.FLUTTER_VERSION` in `.devcontainer/devcontainer.json`
  and rebuild. Use **Dev Containers: Rebuild Container Without Cache** to refresh `stable`.

The writable pub cache at `/home/vscode/.pub-cache` uses a Docker volume per
workspace and engine. Rebuilds reuse downloads. When upgrading from earlier
2.x versions, review the app's root Dockerfile before moving or removing it.
The template now keeps its own Dockerfile under `.devcontainer/`.

### Faster first builds on Linux

When your Linux UID or GID differs from the image default, Dev Containers
can copy the SDK into a new layer while changing its owner. To set the IDs
before the SDK download, start Dev Containers with both variables set on
the host. For example, with the Dev Container CLI, run this in your project.

```sh
FLUTTER_DEVCONTAINER_UID="$(id -u)" FLUTTER_DEVCONTAINER_GID="$(id -g)" \
  devcontainer up --workspace-folder .
```

The Linux smoke test sets these automatically. Without them, the usual
Dev Containers UID adjustment still applies.

## Platform limits

`flutter build linux` compiles a desktop app. Running it requires a display server.
Android is disabled. To enable it, add an SDK and run `flutter config --enable-android`.
Emulators and device forwarding are not included. iOS and macOS builds need
Xcode on a Mac outside the container.

## Security update requirements

For [GHSA-frr6-h895-5pxp](https://github.com/dart-lang/sdk/security/advisories/GHSA-frr6-h895-5pxp),
use at least Flutter 3.47.8 and Dart 3.13.7. Rebuild containers without cache
and rebuild Linux binaries. Before SDK download, the Dockerfile upgrades Debian,
requires `ca-certificates >= 20250419~deb12u2` and fails on pending upgrades.
The container removes passwordless sudo.

### Chromium sandbox profile

The [Playwright profile](https://github.com/microsoft/playwright/blob/ae935a43d9e376e4759548f6b3c6905c7b282333/utils/docker/seccomp_profile.json)
is distributed under [Apache-2.0](.devcontainer/LICENSE.seccomp). It denies
syscalls by default, allows `clone`, `setns` and `unshare` for Chromium namespaces,
and locally returns `ENOSYS` for `clone3` so glibc falls back to `clone`.
The launcher strips Flutter's `--no-sandbox`. CI checks PID and network namespaces
and Seccomp-BPF inside Chromium.

If startup fails, check the profile path on the Docker client and the host's
AppArmor and namespace policies. Keep sandboxing enabled. No privileged mode,
`SYS_ADMIN` or unconfined seccomp is required.

### CI reports and release policy

Both architectures run on PRs, pushes to `main` and Mondays at 03:17 UTC
(12:17 Japan time). For an audit only, choose **Actions → Validate and Publish
Dev Container Templates → Run workflow** and leave **publish** unchecked.
Reruns retain the original publication intent.

Each job's **Summary** shows build outcomes and independent audits. A failed
step leaves later audits running when their inputs exist. Download
`security-*` artifacts within 14 days.

| Audit | Blocks publication | Evidence |
|---|---|---|
| CLI | High/Critical npm findings by package | `cli-audit.json`, `cli-package-lock.json`, npm logs |
| SDK | Affected stable Flutter or Dart versions, incomplete feed or unsupported High/Critical advisory | `sdk-version.json`, `sdk-advisories.json` with pages and package/advisory pairs |
| Image | Fixable High/Critical OS package/CVE pairs | `image-id.txt`, `image-ref.txt`, `os-vulnerabilities.json`, `os-sbom.cdx.json`, `security-summary.json`, Trivy logs and version |

Review **unfixed** High/Critical OS findings before release even on a pass.
Counts use different units. The checks cover the installed CLI dependency
tree, SDK advisories and tested image OS packages. They cannot rule out all
vulnerabilities in bundled JavaScript or future app dependencies.

### Investigating and rerunning audits

Start with `audit-summary.json` or `audit-summary.md` for the decision, reasons
and counts. The JSON includes the commit, run, architecture, image and versions.

- **findings** — Upgrade the affected package or SDK.
- **error** — Check the report and stderr. For SDK HTTP 401/403, check
  `GITHUB_TOKEN` permissions and Actions policy without printing credentials.
  Network failures, HTTP 429 and 5xx get three retries after 1, 2 and 4 seconds.
- **skipped** — Restore the missing prerequisite, such as CLI installation,
  container startup or runner access to upstream services.

Fix the cause and run a fresh audit. The final gate checks passing results
against the saved reports, including SDK pages and image identity. Missing
evidence, failed required steps and incomplete checks block publication.

Only pushes to `main` or manual `publish=true` runs on `main` can publish after
both jobs pass and the `ghcr` environment approves. Verify required reviewers,
main-only deployment, branch rules, Actions SHA enforcement and secret
protection in GitHub settings before release.
