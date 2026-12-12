# Flutter Dev Container

Develop Flutter Web and build Linux apps in VS Code or GitHub Codespaces on
amd64 or arm64. The container includes the Flutter SDK, Dart, Chromium and
Linux build tools. Android and Apple toolchains are [outside its scope](src/flutter/README.md#platform-limits).

## Add Flutter to a project

From this checkout, point the command at an **existing folder**, either empty
or containing your app. Installation needs Bash and Python 3.

```sh
bash test/flutter-smoke.sh --apply-only ../my-app
```

This creates only `.devcontainer/` and fills in the default Flutter version.
It stops if `.devcontainer/` or `.devcontainer.json` already exists. To merge
settings, apply to an empty folder first and review the four files.

1. Start Docker and install the VS Code [Dev Containers extension](https://marketplace.visualstudio.com/items?itemName=ms-vscode-remote.remote-containers).
2. Open the **app folder** in VS Code and run **Dev Containers: Reopen in Container**.
   With a root `pubspec.yaml`, setup runs `flutter pub get`. For an empty folder,
   [create an app](src/flutter/README.md#start-a-new-application).
3. Press **F5** with **Flutter Web (browser preview)** and open port **3000**
   in the Ports panel. For breakpoints, use [headless Chrome](src/flutter/README.md#run-and-debug).

For Codespaces, commit the configuration to the branch you open.
To try Flutter in this repository, reopen this checkout in a container and
[create a sample](src/flutter/README.md#start-a-new-application).

[Registry installation](src/flutter/README.md#apply-to-an-existing-project) ·
[SDK and cache](src/flutter/README.md#sdk-selection-and-updates) ·
[Audit reports and publication](src/flutter/README.md#ci-reports-and-release-policy)

![Flutter in VS Code](assets/devcontainer-demo.png)

## Contributing

### Lightweight checks

Run from the repository root with Git, Python 3 and Bash. No Docker, credentials
or additional Python packages are required.

```sh
set -eu
git --version
python3 --version
bash --version
python3 -m unittest discover -s test -p 'test_*.py' -v
bash -n test/flutter-smoke.sh
git diff --check
```

### Validate the full container locally

With Docker running, Node.js 20+, npx, Bash and Python 3, run the CI smoke test.

```sh
npx --yes --package=@devcontainers/cli@0.90.0 -- bash test/flutter-smoke.sh
```

It installs the template, runs analysis and VM/Chromium tests, builds Web and
Linux, then recreates the container and checks offline package resolution.
The test removes its container and pub volume. It prints and retains a separate
sample under `${XDG_CACHE_HOME:-$HOME/.cache}/devcontainer-template/` per run.

### Maintain the template with Codex Cloud

Use the private [Cloud environment](https://learn.chatgpt.com/docs/environments/cloud-environments)
`devcontainer-template-maintenance` for `techiro/devcontainer-template`.
Keep **Only me** access, allow only `github.com` and `api.github.com`, disable
public internet and Package managers presets, and use no secrets or Start skill.
Use the lightweight checks above as the Install script. Republish setup changes
and verify them in a fresh task.

Use the connected GitHub integration. Verify branch and PR creation, check
access and job logs on a documentation PR before unattended maintenance.
Local GitHub CLI credentials do not carry over. Keep Flutter and Docker in CI.

Open a focused PR from current `main`. Check the latest commit on both
`ubuntu-latest` and `ubuntu-24.04-arm`, inspect the security artifacts and
confirm `deploy` was skipped. Fix failures and recheck the new commit.
Preserve Chromium sandboxing and release checks. Report local tests, CI,
security findings and manual IDE checks separately. Stop at the PR unless
merging or publishing was explicitly requested.

## License

[MIT](LICENSE)
