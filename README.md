# Commute Bike Tracker

Local-first Bike Tracking application built with .NET Aspire orchestration, .NET 11 Minimal API, F# domain modules, and a React frontend.

## Current Feature Slice

- Local user signup with name and PIN
- PIN protection through salted, non-reversible hashing (PBKDF2)
- Duplicate-name rejection using trimmed, case-insensitive normalization
- User identification with progressive retry delay (up to 30 seconds)
- User registration outbox with background retry until successful publication
- Manual bike expense entry with date, amount, optional note, and optional receipt
- Expense history with date filtering, inline edit, soft delete, and receipt management
- Dashboard expense summary with manual totals, oil-change savings, and net position
- Multiple bikes with a unique 4-letter ID, optional picture and starting miles; choose a bike per ride, preset, or CSV import (`Bike` column); miles-per-bike pies on Year Stats and Advanced Stats

## Project Structure

- src/BikeTracking.AppHost - Aspire orchestration host
- src/BikeTracking.Api - Minimal API service
- src/BikeTracking.ServiceDefaults - Shared Aspire defaults and telemetry wiring
- src/BikeTracking.Domain.FSharp - Domain event and type modules (F#)
- src/BikeTracking.Frontend - React + Vite frontend app

## Prerequisites

### Recommended: DevContainer (All-in-One Setup)

**This project is optimized for development inside a DevContainer.** All tools, runtimes, and dependencies are pre-configured.

1. Install [Visual Studio Code](https://code.visualstudio.com/) and the [Dev Containers extension](https://marketplace.visualstudio.com/items?itemName=ms-vscode-remote.remote-containers)
2. Open the repository in VS Code
3. Press `Ctrl+Shift+P` (or `Cmd+Shift+P` on macOS), type "Dev Containers: Open Folder in Container", and select it
4. VS Code will build and start the DevContainer (first run takes ~2-3 minutes)
5. Once connected, all dependencies are ready:
   - .NET 11 SDK
   - Node.js 24+ with npm
   - CSharpier for code formatting
   - Recommended VS Code extensions pre-installed

### Local Development (If Not Using DevContainer)

- .NET SDK 10.x
- Node.js 24+ and npm
- CSharpier global tool (required for formatting checks):

```powershell
dotnet tool install csharpier -g
```

run it with `csharpier format .` from the repo root to format all C# code.

- Helpful editor integration: VS Code CSharpier extension (`csharpier.csharpier-vscode`)

## Quick Start

### Inside DevContainer

Once the DevContainer is connected (see Prerequisites above), all dependencies are pre-installed. Open a terminal in VS Code and run:

```bash
dotnet run --project src/BikeTracking.AppHost
```

The Aspire AppHost will:
- Build the entire solution
- Start the API service
- Start the React frontend (compiled)
- Open the Aspire Dashboard at `http://localhost:19629`

From the dashboard, launch the frontend and API services.

### Local Development (Without DevContainer)

1. Install frontend dependencies:

```powershell
cd src/BikeTracking.Frontend
npm install
```

2. Run the full local app through Aspire:

```powershell
cd ../.. 
dotnet run --project src/BikeTracking.AppHost
```

3. Open Aspire dashboard and launch:
- frontend service for the signup and identify screen
- api service for local identity endpoints


## Aspire Update

https://aspire.dev/whats-new/aspire-13-2/#-upgrade-to-aspire-132
`aspire update --self`
`aspire update`

## Git Credentials Setup (DevContainer)

https://code.visualstudio.com/remote/advancedcontainers/sharing-git-credentials was very helpful.

# Make sure you're running as an Administrator on your Windows host to manage the ssh-agent service:
Set-Service ssh-agent -StartupType Automatic
Start-Service ssh-agent
Get-Service ssh-agent


I did this to avoid getting commits from the wrong user. This is optional for you. If you have the straight forward setup, you don't need to mount ~/.ssh as the Forwarding should work fine. 

The DevContainer mounts your host `~/.ssh` directory read-only at `/root/.ssh-host`, then copies it to `/root/.ssh` with correct permissions during `postCreateCommand`. This is necessary because SSH rejects config files with world-writable permissions (common on Windows-mounted filesystems).

The SSH config can be set up for two GitHub accounts — a personal account and a company account — using named hosts:


```
Host github.com-personal
  HostName github.com
  IdentityFile ~/.ssh/youruser_github

Host github.com
  HostName github.com
  IdentityFile ~/.ssh/yourcompany_github
```

Use the appropriate host alias when cloning:

```bash
# Personal repos
git clone git@github.com-personal:your-username/your-repo.git

# Company repos
git clone git@github.com:omnitech-org/your-repo.git
```

Verify connectivity:

```bash
ssh -T git@github.com-personal
ssh -T git@github.com
```


## Local Identity Endpoints

- GET / - API status
- POST /api/users/signup - create local user record and queue UserRegistered event
- POST /api/users/identify - authorize user by normalized name and PIN

## Local Scope Boundaries

- This slice is local-only and intentionally excludes OAuth and Azure hosting.
- Name and PIN are validated on client and server.
- PIN plaintext is never stored or emitted in events.
- Future cloud and OAuth expansion will be delivered in a separate feature.

## Local User-Machine Install Approach

For local-first deployment to end-user machines, the default persistence model is a local SQLite file.

- No separate database installation or database service is required.
- The API currently defaults to a local SQLite file named biketracking.local.db.
- Startup applies EF Core migrations automatically to create or update schema.
- For packaged installs, place the SQLite file in a user-writable application-data folder rather than the application install directory.
- Before schema upgrades, create a safety backup copy of the SQLite file.
- Use SQL Server LocalDB or SQL Server Express only when local multi-user requirements exceed the single-user SQLite profile.

## Advanced Statistics Dashboard

Navigate to `/dashboard/advanced` (or click **Advanced Stats** in the top nav, or **View Advanced Stats →** on the main dashboard) for a deep-dive into your savings.

- Gallons of gas saved, fuel cost avoided, and IRS mileage-rate savings — broken down by **week**, **month**, **year**, and **all time**.
- Fuel-cost values are marked **Est.** when a fallback gas-price lookup was used because no price was recorded at ride time.
- Three personalised, rule-based suggestion cards: **Consistency** (rode this week), **Milestone** (combined savings crossed a threshold), and **Comeback** (inactive for >7 days).
- Reminder cards prompt you to set your average car MPG and mileage rate in Settings when those values are missing.

## Bike Expense Tracking

The expense tracking slice adds a full local-first workflow for bike ownership costs.

- Record manual expenses with required date and amount.
- Attach an optional receipt in JPEG, PNG, WEBP, or PDF format up to 5 MB.
- Browse expense history with date filters, inline edit, delete, and receipt replacement/removal.
- View dashboard totals that combine manual expenses with automatic oil-change savings.

Receipt upload failures are handled as non-fatal storage errors when recording a new expense. If receipt storage fails because of a non-writable path, permission issue, or disk/storage error, the expense is still saved and the UI shows that the receipt was not attached.

## Receipt Storage

Receipt files are stored in a `receipts/` folder next to the configured SQLite database file.

- Default development database: `src/BikeTracking.Api/biketracking.local.db`
- Default development receipt root: `src/BikeTracking.Api/receipts/`
- If `ConnectionStrings:BikeTracking` points to a different SQLite path, the receipt root moves with it.

The storage rule is:

- Database: `/path/to/biketracking.local.db`
- Receipts: `/path/to/receipts/`

For packaged installs, configure the SQLite database in a user-writable app-data directory and allow the app to create the sibling `receipts/` directory there.

Suggested packaged-install locations:

- Windows: `%LocalAppData%/CommuteBikeTracker/biketracking.local.db` and `%LocalAppData%/CommuteBikeTracker/receipts/`
- macOS: `~/Library/Application Support/CommuteBikeTracker/biketracking.local.db` and `~/Library/Application Support/CommuteBikeTracker/receipts/`
- Linux: `${XDG_DATA_HOME:-~/.local/share}/CommuteBikeTracker/biketracking.local.db` and `${XDG_DATA_HOME:-~/.local/share}/CommuteBikeTracker/receipts/`

When deploying outside development, prefer setting the database path explicitly with configuration such as `ConnectionStrings__BikeTracking` so both the database and receipt root land in the intended writable directory.

## Backup And Restore

Back up the SQLite database file and the sibling `receipts/` directory together. Keeping only one of them can leave expense records pointing at missing attachments or leave orphaned receipt files with no matching expense rows.

Recommended backup workflow:

1. Stop the application.
2. Copy `biketracking.local.db`.
3. Copy the entire `receipts/` directory from the same parent folder.
4. Store both copies together with the same timestamp.

Recommended restore workflow:

1. Stop the application.
2. Restore `biketracking.local.db` to the configured data directory.
3. Restore the matching `receipts/` directory to the same parent folder.
4. Start the application and verify expense history plus a few receipt downloads.

If the application is upgraded and migrations are about to run, make the backup before first startup on the new version.


## Automated Tests

frontend unit tests: `npm run test:unit` (Vitest)

frontend end-to-end tests: `npm run test:e2e` (Playwright)
- These use the local SQLlite database, so they are more like integration tests. The values are thrown away after each test, but they do test the full stack of the API and database layers.

backend tests: `dotnet test` from repo root (xUnit)

formatting: `dotnet csharpier format .`

frontend lint: `cd src/BikeTracking.Frontend && npm run lint`

These are ran in the .github\workflows\ci.yml pipeline on every PR


## Desktop Deployment (Tauri 2)

BikeTracking packages as native desktop installers for Windows (.exe) and Linux (.deb) via Tauri 2.

Flow: commit to main → release-please bumps version & tags → release.yml builds installers (including bundled API) & publishes.

**The installer is fully self-contained.** The .NET API is bundled as a Tauri sidecar binary — no separate installation or manual startup required. On launch, the Tauri shell spawns the API automatically; on close, it terminates it cleanly.

### Architecture: Tauri Sidecar

```
BikeTracking (Tauri shell)
├── React frontend (embedded in binary)
└── BikeTracking.Api sidecar (self-contained .NET binary)
    └── SQLite DB  (~/.local/share/BikeTracking/ or %APPDATA%\BikeTracking\)
```

- Sidecar spawned in `lib.rs setup()` via `tauri-plugin-shell`
- Sidecar killed on `WindowEvent::Destroyed` (no orphaned processes)
- API port: `5079` (fixed; configurable via `app.conf.json`)
- Frontend polls `GET /health` on startup; shows spinner until API ready, error if >10s

### Local Build (DevContainer)

Prerequisites: DevContainer includes Rust stable + WebKit GTK libs. If local, install:

```bash
rustup toolchain install stable --no-modify-path
# Ubuntu/Debian:
sudo apt-get install libwebkit2gtk-4.1-dev libgtk-3-dev libayatana-appindicator3-dev librsvg2-dev
# Fedora/RHEL:
sudo dnf install webkit2gtk4.1-devel gtk3-devel libappindicator-gtk3-devel librsvg2-devel
```

For local Tauri dev, publish the API sidecar binary first:

```bash
# Linux
dotnet publish src/BikeTracking.Api/BikeTracking.Api.csproj \
  --configuration Release --self-contained true --runtime linux-x64 \
  -p:PublishSingleFile=true --output src/BikeTracking.Frontend/src-tauri/binaries/
mv src/BikeTracking.Frontend/src-tauri/binaries/BikeTracking.Api \
   src/BikeTracking.Frontend/src-tauri/binaries/BikeTracking.Api-x86_64-unknown-linux-gnu
chmod +x src/BikeTracking.Frontend/src-tauri/binaries/BikeTracking.Api-x86_64-unknown-linux-gnu

# Windows (PowerShell)
dotnet publish src/BikeTracking.Api/BikeTracking.Api.csproj `
  --configuration Release --self-contained true --runtime win-x64 `
  -p:PublishSingleFile=true --output src/BikeTracking.Frontend/src-tauri/binaries/
Rename-Item src/BikeTracking.Frontend/src-tauri/binaries/BikeTracking.Api.exe `
            BikeTracking.Api-x86_64-pc-windows-msvc.exe
```

Build dev binary with hot-reload:

```bash
cd src/BikeTracking.Frontend
npm run tauri:dev
```

Opens native window. API sidecar starts automatically.

Build release installers (output → `src-tauri/target/release/bundle/`):

```bash
cd src/BikeTracking.Frontend
npm run tauri:build
```

Outputs:
- Windows: `BikeTracking_{version}_x64-setup.exe`
- Linux: `biketracking_{version}_amd64.deb`

### Dependencies

- **@tauri-apps/cli@^2**: Desktop shell + Vite integration
- **@tauri-apps/api@^2**: JS API for native features
- **tauri-plugin-shell ^2**: Sidecar spawn/kill lifecycle
- **Rust 1.80+**: Minimal shell binary (`src-tauri/src/lib.rs`)
- **WebKit2GTK 4.1** (Linux): WebView renderer
- **.NET 11**: Compiled into sidecar binary (self-contained — not required on user machine)

See `package.json` + `src-tauri/Cargo.toml` for locked versions.

### Release Pipeline (GitHub Actions)

Triggered by:
- Git tag push: `git tag v0.1.0 && git push origin v0.1.0`
- Manual dispatch: GitHub Actions UI → `release` workflow → Run workflow

Pipeline stages:

1. **release-please**: Monitors conventional commits on `main`. Opens release PR with bumped `package.json` + `Cargo.toml` versions + auto-generated `CHANGELOG.md`.
2. **build-frontend** + **publish-api-windows** + **publish-api-linux** (parallel): Frontend builds `dist/`; API published as self-contained binary per platform.
3. **package-windows**: Downloads `dist/` + Windows API binary → places in `src-tauri/binaries/` → `tauri build --bundles nsis`.
4. **package-linux**: Downloads `dist/` + Linux API binary → places in `src-tauri/binaries/` → `tauri build --bundles deb`.
5. **smoke-test-api**: Validates `GET /health` returns 200 on published API binary.
6. **publish-release**: Downloads both installers, computes SHA-256 checksums, creates GitHub Release.

Versioning:
- Conventional commit prefixes → semver bumps: `feat:` → minor, `fix:` → patch, `feat!:` / `BREAKING CHANGE:` → major
- Merge release PR → tag auto-created → pipeline triggers → installers published
- On manual dispatch without version input: version patched in CI workspace only (no commit to `main`); `release-please` owns version files in the repo

Release notes auto-generated from commits since previous tag. Grouped by type (Features, Bug Fixes, Chores).

### Pre-release Builds

Tag format: `v0.1.0-alpha`, `v0.1.0-rc.1` → marked `pre-release` on GitHub, not latest stable.
## Update SpecKit

https://github.com/github/spec-kit/blob/main/docs/upgrade.md

`specify update --self`

Force .specify/ instructions files update
`specify init --here --force --integration copilot`



## Using Matt Pocock's AI Hero Skills 
I'm using Matt Pocock's skills to compare to the speckit approach and augment.

first time setup:
`npm list -g skills`
`npx skills@latest add mattpocock/skills`

### Update
`npx skills@latest update`

It interacts with skills-lock.json