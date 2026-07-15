# Veracode Manual Packaging Scripts

This directory contains scripts for manually packaging .NET projects for Veracode Static Analysis.

## Features

Both scripts provide the same functionality:

✅ **Automatic Property Detection**
- Detects `<SelfContained>true</SelfContained>` in .csproj files
- Detects `<PublishSelfContained>true</PublishSelfContained>` in .csproj files

✅ **Framework-Dependent Deployment Override**
- Always adds `--self-contained false` to dotnet publish command
- Adds `-p:SelfContained=false` when SelfContained=true is detected
- Adds `-p:PublishSelfContained=false` when PublishSelfContained=true is detected

✅ **Smart Project Filtering**
- Automatically skips test projects (xunit, nunit, MSTest)
- Processes only projects suitable for Veracode analysis

✅ **Veracode-Optimized Output**
- Creates properly named zip files: `veracode-auto-pack-{ProjectName}-dotnet.zip`
- Excludes unnecessary files (resources.dll, runtimes, etc.)
- Organized output in `.veracode/manual/artifacts/` directory

---

## Scripts Available

### 1. Shell Script (Linux/macOS/WSL)
**File:** `manual-package.sh`

### 2. PowerShell Script (Windows/Cross-platform)
**File:** `manual-package.ps1`

---

## Usage

### Shell Script (Bash/sh)

From the **project root directory**:

```bash
# Basic usage
sh .veracode/manual-package.sh

# Or with bash
bash .veracode/manual-package.sh

# Make executable and run
chmod +x .veracode/manual-package.sh
./.veracode/manual-package.sh
```

**With Environment Variables:**

```bash
# Custom output directory
OUTPUT_DIR=/tmp/my-artifacts sh .veracode/manual-package.sh

# Custom configuration
CONFIGURATION=Release sh .veracode/manual-package.sh

# Custom target framework
FRAMEWORK=net8.0 sh .veracode/manual-package.sh

# All together
OUTPUT_DIR=./artifacts CONFIGURATION=Release FRAMEWORK=net8.0 sh .veracode/manual-package.sh
```

### PowerShell Script

From the **project root directory**:

```powershell
# Basic usage (Windows PowerShell)
.\.veracode\manual-package.ps1

# With PowerShell Core on Linux/macOS
pwsh ./.veracode/manual-package.ps1
```

**With Parameters:**

```powershell
# Custom output directory
.\.veracode\manual-package.ps1 -OutputDir "C:\temp\artifacts"

# Custom configuration
.\.veracode\manual-package.ps1 -Configuration "Release"

# Custom target framework
.\.veracode\manual-package.ps1 -Framework "net8.0"

# All together
.\.veracode\manual-package.ps1 -OutputDir "./artifacts" -Configuration "Release" -Framework "net8.0"
```

---

## Output Location

### Default Output Directory
```
.veracode/manual/artifacts/
```

### Directory Structure
```
.veracode/
├── manual-package.sh          # Shell script
├── manual-package.ps1          # PowerShell script
└── manual/
    └── artifacts/
        ├── veracode-auto-pack-project1-dotnet.zip
        ├── veracode-auto-pack-project2-dotnet.zip
        └── packages.txt        # List of created packages
```

---

## What the Scripts Do

### 1. Discovery Phase
- Searches for all `.csproj` files in the project
- Excludes `obj/`, `bin/`, `.git/`, and `node_modules/` directories
- Skips test projects automatically

### 2. Analysis Phase
For each project file:
- ✓ Checks for `<SelfContained>true</SelfContained>`
- ✓ Checks for `<PublishSelfContained>true</PublishSelfContained>`
- ✓ Extracts target framework (TargetFramework or TargetFrameworks)
- ✓ Determines if it's a test project

### 3. Build Phase
Executes `dotnet publish` with:

**Always Added:**
```bash
--self-contained false
--configuration Debug
-p:BlazorEnableCompression=false
-p:PublishReadyToRun=false
-p:PublishSingleFile=false
-p:PublishTrimmed=false
-p:PublishAot=false
-p:SatelliteResourceLanguages='en'
-p:TrimmerRemoveSymbols=false
-p:TreatWarningsAsErrors=false
-p:UseAppHost=false
```

**Conditionally Added:**
```bash
-p:SelfContained=false              # If <SelfContained>true</SelfContained> detected
-p:PublishSelfContained=false       # If <PublishSelfContained>true</PublishSelfContained> detected
--framework {detected-framework}    # If TargetFramework found
```

### 4. Packaging Phase
- Creates zip archive from published output
- Excludes unnecessary files:
  - `*.resources.dll`
  - `runtimes/*`
  - `wwwroot/*`
  - `roslyn/*`
  - `CodeCoverage/*`

### 5. Summary Report
Displays:
- ✓ Number of successful packages
- ✗ Number of failed packages
- 📦 List of created zip files
- 📂 Output directory location

---

## Command Examples by Scenario

### Scenario 1: Standard Build
```bash
# Shell
sh .veracode/manual-package.sh

# PowerShell
.\.veracode\manual-package.ps1
```
**Output:** `.veracode/manual/artifacts/veracode-auto-pack-*-dotnet.zip`

### Scenario 2: Release Configuration
```bash
# Shell
CONFIGURATION=Release sh .veracode/manual-package.sh

# PowerShell
.\.veracode\manual-package.ps1 -Configuration Release
```

### Scenario 3: Specific Framework
```bash
# Shell
FRAMEWORK=net8.0 sh .veracode/manual-package.sh

# PowerShell
.\.veracode\manual-package.ps1 -Framework net8.0
```

### Scenario 4: Custom Output Location
```bash
# Shell
OUTPUT_DIR=/custom/path sh .veracode/manual-package.sh

# PowerShell
.\.veracode\manual-package.ps1 -OutputDir "C:\custom\path"
```

---

## Example Output

```
=========================================
Veracode .NET Manual Package Script
=========================================

[INFO] Starting .NET project packaging...
[INFO] dotnet CLI found: 8.0.100
[INFO] Project root: /path/to/project
[INFO] Output directory: /path/to/project/.veracode/manual/artifacts
[INFO] Searching for .csproj files...
[INFO] Found 2 .csproj file(s)

[INFO] Processing: /path/to/project/MyApp/MyApp.csproj
[INFO]   ├─ Target Framework: net8.0
[WARN]   ├─ Detected <SelfContained>true</SelfContained> - adding override
[INFO]   ├─ Publishing project...
[INFO]   ├─ Publish successful
[INFO]   ├─ Creating archive: veracode-auto-pack-MyApp-dotnet.zip
[INFO]   ├─ Created: veracode-auto-pack-MyApp-dotnet.zip (4.5 MB)
[INFO]   └─ Package ready: veracode-auto-pack-MyApp-dotnet.zip

[INFO] Processing: /path/to/project/MyApp.Tests/MyApp.Tests.csproj
[WARN]   └─ Skipping test project

=========================================
[INFO] Packaging complete!
[INFO]   ├─ Successful: 1
[INFO]   └─ Output directory: .veracode/manual/artifacts

[INFO] Created packages:
  • veracode-auto-pack-MyApp-dotnet.zip
=========================================
```

---

## Troubleshooting

### Error: "dotnet CLI is not installed"
**Solution:** Install .NET SDK from https://dotnet.microsoft.com/download

### Error: "No .csproj files found"
**Solution:** Make sure you're running from the project root directory

### Error: "Publish failed"
**Solutions:**
1. Check the build log at `/tmp/dotnet_publish_*.log` (shell) or temp directory (PowerShell)
2. Verify the project builds normally: `dotnet build`
3. Check for missing dependencies or NuGet package issues

### Warning: "Skipping test project"
**This is normal** - Test projects are automatically excluded from packaging

### Custom Framework Not Working
**Solution:** Make sure the framework exists in the project:
```bash
# Check available frameworks in .csproj
grep -E "TargetFramework" MyApp.csproj
```

---

## Prerequisites

### Required
- ✅ .NET SDK 6.0 or later installed
- ✅ `dotnet` command available in PATH

### Optional
- `zip` command (shell script) - Usually pre-installed on Linux/macOS
- PowerShell 5.1+ (PowerShell script) - Pre-installed on Windows

---

## Integration with CI/CD

### GitHub Actions
```yaml
- name: Package for Veracode
  run: bash .veracode/manual-package.sh
  
- name: Upload Artifacts
  uses: actions/upload-artifact@v3
  with:
    name: veracode-packages
    path: .veracode/manual/artifacts/*.zip
```

### GitLab CI
```yaml
veracode-package:
  script:
    - sh .veracode/manual-package.sh
  artifacts:
    paths:
      - .veracode/manual/artifacts/*.zip
```

### Azure DevOps
```yaml
- script: pwsh .veracode/manual-package.ps1
  displayName: 'Package for Veracode'
  
- task: PublishBuildArtifacts@1
  inputs:
    pathToPublish: '.veracode/manual/artifacts'
    artifactName: 'veracode-packages'
```

---

## Support

For issues or questions:
1. Check the build logs in `/tmp/dotnet_publish_*.log`
2. Verify project builds with: `dotnet build`
3. Review Veracode documentation: https://docs.veracode.com/

---

## Version History

- **v1.0** - Initial release with SelfContained and PublishSelfContained detection
- Support for both shell and PowerShell environments
- Automatic test project exclusion
- Veracode-optimized zip packaging
