#####################################################################
# Veracode Manual Package Script for .NET Projects (PowerShell)
# 
# This script detects SelfContained and PublishSelfContained properties
# in .csproj files and executes dotnet publish with appropriate overrides
# to ensure framework-dependent deployment.
#####################################################################

#Requires -Version 5.1

[CmdletBinding()]
param(
    [Parameter(Mandatory=$false)]
    [string]$OutputDir = "",
    
    [Parameter(Mandatory=$false)]
    [string]$Configuration = "Debug",
    
    [Parameter(Mandatory=$false)]
    [string]$Framework = ""
)

# Set strict mode and stop on errors
$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest

# Script configuration
$script:SuccessCount = 0
$script:FailCount = 0

#####################################################################
# Helper Functions
#####################################################################

function Write-ColoredMessage {
    param(
        [Parameter(Mandatory=$true)]
        [string]$Message,
        
        [Parameter(Mandatory=$false)]
        [ValidateSet("Info", "Success", "Warning", "Error")]
        [string]$Level = "Info"
    )
    
    $color = switch ($Level) {
        "Info"    { "Cyan" }
        "Success" { "Green" }
        "Warning" { "Yellow" }
        "Error"   { "Red" }
    }
    
    $prefix = switch ($Level) {
        "Info"    { "[INFO]" }
        "Success" { "[SUCCESS]" }
        "Warning" { "[WARN]" }
        "Error"   { "[ERROR]" }
    }
    
    Write-Host "$prefix $Message" -ForegroundColor $color
}

function Write-Header {
    Write-Host ""
    Write-Host "=========================================" -ForegroundColor Blue
    Write-Host "Veracode .NET Manual Package Script" -ForegroundColor Blue
    Write-Host "=========================================" -ForegroundColor Blue
    Write-Host ""
}

function Test-DotNetInstalled {
    try {
        $dotnetVersion = dotnet --version
        Write-ColoredMessage "dotnet CLI found: $dotnetVersion" -Level Info
        return $true
    }
    catch {
        Write-ColoredMessage "dotnet CLI is not installed or not in PATH" -Level Error
        return $false
    }
}

function Get-ProjectProperty {
    param(
        [Parameter(Mandatory=$true)]
        [string]$CsprojPath,
        
        [Parameter(Mandatory=$true)]
        [string]$PropertyName
    )
    
    try {
        [xml]$projectXml = Get-Content -Path $CsprojPath -ErrorAction Stop
        
        # Search through all PropertyGroup elements
        foreach ($propertyGroup in $projectXml.Project.PropertyGroup) {
            $property = $propertyGroup.$PropertyName
            if ($property) {
                return $property
            }
        }
        
        return $null
    }
    catch {
        Write-ColoredMessage "Failed to parse project file: $CsprojPath" -Level Warning
        return $null
    }
}

function Test-SelfContained {
    param(
        [Parameter(Mandatory=$true)]
        [string]$CsprojPath
    )
    
    $value = Get-ProjectProperty -CsprojPath $CsprojPath -PropertyName "SelfContained"
    return ($value -eq "true")
}

function Test-PublishSelfContained {
    param(
        [Parameter(Mandatory=$true)]
        [string]$CsprojPath
    )
    
    $value = Get-ProjectProperty -CsprojPath $CsprojPath -PropertyName "PublishSelfContained"
    return ($value -eq "true")
}

function Get-TargetFramework {
    param(
        [Parameter(Mandatory=$true)]
        [string]$CsprojPath
    )
    
    # Try TargetFramework (singular) first
    $framework = Get-ProjectProperty -CsprojPath $CsprojPath -PropertyName "TargetFramework"
    
    # If not found, try TargetFrameworks (plural) and get first one
    if (-not $framework) {
        $frameworks = Get-ProjectProperty -CsprojPath $CsprojPath -PropertyName "TargetFrameworks"
        if ($frameworks) {
            $framework = ($frameworks -split ';')[0].Trim()
        }
    }
    
    return $framework
}

function Test-IsTestProject {
    param(
        [Parameter(Mandatory=$true)]
        [string]$CsprojPath
    )
    
    try {
        [xml]$projectXml = Get-Content -Path $CsprojPath -ErrorAction Stop
        
        # Check for IsTestProject property
        $isTestProject = Get-ProjectProperty -CsprojPath $CsprojPath -PropertyName "IsTestProject"
        if ($isTestProject -eq "true") {
            return $true
        }
        
        # Check for test frameworks in PackageReference
        foreach ($itemGroup in $projectXml.Project.ItemGroup) {
            if ($itemGroup.PackageReference) {
                foreach ($packageRef in $itemGroup.PackageReference) {
                    $include = $packageRef.Include
                    if ($include -match "xunit|nunit|MSTest|NUnit|XUnit") {
                        return $true
                    }
                }
            }
        }
        
        return $false
    }
    catch {
        return $false
    }
}

function Build-PublishCommand {
    param(
        [Parameter(Mandatory=$true)]
        [string]$CsprojPath,
        
        [Parameter(Mandatory=$true)]
        [string]$OutputPath,
        
        [Parameter(Mandatory=$true)]
        [bool]$HasSelfContained,
        
        [Parameter(Mandatory=$true)]
        [bool]$HasPublishSelfContained,
        
        [Parameter(Mandatory=$false)]
        [string]$TargetFramework
    )
    
    $arguments = @(
        "publish"
        $CsprojPath
        "--configuration", $Configuration
        "--output", $OutputPath
        "--self-contained", "false"
    )
    
    # Add framework if specified
    if ($TargetFramework) {
        $arguments += "--framework"
        $arguments += $TargetFramework
    }
    
    # Standard Veracode flags
    $arguments += @(
        "-p:BlazorEnableCompression=false"
        "-p:PublishReadyToRun=false"
        "-p:PublishSingleFile=false"
        "-p:PublishTrimmed=false"
        "-p:PublishAot=false"
        "-p:SatelliteResourceLanguages='en'"
        "-p:TrimmerRemoveSymbols=false"
        "-p:TreatWarningsAsErrors=false"
        "-p:UseAppHost=false"
    )
    
    # Override SelfContained if detected
    if ($HasSelfContained) {
        $arguments += "-p:SelfContained=false"
        Write-ColoredMessage "  ├─ Detected <SelfContained>true</SelfContained> - adding override" -Level Warning
    }
    
    # Override PublishSelfContained if detected
    if ($HasPublishSelfContained) {
        $arguments += "-p:PublishSelfContained=false"
        Write-ColoredMessage "  ├─ Detected <PublishSelfContained>true</PublishSelfContained> - adding override" -Level Warning
    }
    
    return $arguments
}

function New-VeracodeZipArchive {
    param(
        [Parameter(Mandatory=$true)]
        [string]$PublishDir,
        
        [Parameter(Mandatory=$true)]
        [string]$ProjectName,
        
        [Parameter(Mandatory=$true)]
        [string]$OutputDir
    )
    
    $zipName = "veracode-auto-pack-$ProjectName-dotnet.zip"
    $zipPath = Join-Path -Path $OutputDir -ChildPath $zipName
    
    Write-ColoredMessage "Creating archive: $zipName" -Level Info
    
    # Remove old zip if exists
    if (Test-Path $zipPath) {
        Remove-Item $zipPath -Force
    }
    
    try {
        # Get files to include
        $filesToInclude = Get-ChildItem -Path $PublishDir -Recurse -File | Where-Object {
            # Exclude unnecessary files
            $relativePath = $_.FullName.Substring($PublishDir.Length)
            $exclude = $_.Name -like "*.resources.dll" -or
                       $relativePath -like "*\runtimes\*" -or
                       $relativePath -like "*\wwwroot\*" -or
                       $relativePath -like "*\roslyn\*" -or
                       $relativePath -like "*\CodeCoverage\*"
            -not $exclude
        }
        
        # Create zip using .NET compression
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $zip = [System.IO.Compression.ZipFile]::Open($zipPath, [System.IO.Compression.ZipArchiveMode]::Create)
        
        try {
            foreach ($file in $filesToInclude) {
                $relativePath = $file.FullName.Substring($PublishDir.Length + 1)
                $entry = $zip.CreateEntry($relativePath, [System.IO.Compression.CompressionLevel]::Optimal)
                
                $entryStream = $entry.Open()
                try {
                    $fileStream = [System.IO.File]::OpenRead($file.FullName)
                    try {
                        $fileStream.CopyTo($entryStream)
                    }
                    finally {
                        $fileStream.Close()
                    }
                }
                finally {
                    $entryStream.Close()
                }
            }
        }
        finally {
            $zip.Dispose()
        }
        
        $size = (Get-Item $zipPath).Length / 1MB
        Write-ColoredMessage ("  ├─ Created: $zipName ({0:N2} MB)" -f $size) -Level Info
        
        return $zipPath
    }
    catch {
        Write-ColoredMessage "  └─ Failed to create zip: $_" -Level Error
        return $null
    }
}

function Invoke-ProjectPublish {
    param(
        [Parameter(Mandatory=$true)]
        [string]$CsprojPath
    )
    
    $csprojName = [System.IO.Path]::GetFileNameWithoutExtension($CsprojPath)
    
    Write-Host ""
    Write-ColoredMessage "Processing: $CsprojPath" -Level Info
    
    # Check if test project
    if (Test-IsTestProject -CsprojPath $CsprojPath) {
        Write-ColoredMessage "  └─ Skipping test project" -Level Warning
        return $true
    }
    
    # Check for self-contained properties
    $hasSelfContained = Test-SelfContained -CsprojPath $CsprojPath
    $hasPublishSelfContained = Test-PublishSelfContained -CsprojPath $CsprojPath
    
    # Get target framework
    $targetFramework = $Framework
    if (-not $targetFramework) {
        $targetFramework = Get-TargetFramework -CsprojPath $CsprojPath
    }
    
    if ($targetFramework) {
        Write-ColoredMessage "  ├─ Target Framework: $targetFramework" -Level Info
    }
    
    # Create temporary output directory
    $tempOutput = Join-Path -Path $env:TEMP -ChildPath ([Guid]::NewGuid().ToString())
    New-Item -ItemType Directory -Path $tempOutput -Force | Out-Null
    
    try {
        # Build publish command
        $publishArgs = Build-PublishCommand `
            -CsprojPath $CsprojPath `
            -OutputPath $tempOutput `
            -HasSelfContained $hasSelfContained `
            -HasPublishSelfContained $hasPublishSelfContained `
            -TargetFramework $targetFramework
        
        Write-ColoredMessage "  ├─ Publishing project..." -Level Info
        
        # Execute dotnet publish
        $logFile = Join-Path -Path $env:TEMP -ChildPath "dotnet_publish_$PID.log"
        
        # Build the full command as a string for execution
        $dotnetExe = "dotnet"
        $fullCommand = "$dotnetExe $($publishArgs -join ' ')"
        
        # Execute and capture output
        try {
            $output = & $dotnetExe $publishArgs 2>&1
            $exitCode = $LASTEXITCODE
            
            # Save output to log file
            $output | Out-File -FilePath $logFile -Encoding UTF8
        }
        catch {
            $exitCode = 1
            $output = $_.Exception.Message
            $output | Out-File -FilePath $logFile -Encoding UTF8
        }
        
        if ($exitCode -eq 0) {
            Write-ColoredMessage "  ├─ Publish successful" -Level Success
            
            # Create zip archive
            $zipPath = New-VeracodeZipArchive `
                -PublishDir $tempOutput `
                -ProjectName $csprojName `
                -OutputDir $script:OutputDir
            
            if ($zipPath) {
                Write-ColoredMessage "  └─ Package ready: $(Split-Path -Leaf $zipPath)" -Level Success
                Add-Content -Path (Join-Path -Path $script:OutputDir -ChildPath "packages.txt") -Value $zipPath
                $script:SuccessCount++
                return $true
            }
            else {
                $script:FailCount++
                return $false
            }
        }
        else {
            Write-ColoredMessage "  └─ Publish failed (Exit code: $exitCode)" -Level Error
            Write-ColoredMessage "      Check log: $logFile" -Level Error
            
            if (Test-Path $logFile) {
                Write-Host ""
                Write-Host "--- Build Output ---" -ForegroundColor Red
                Get-Content $logFile | ForEach-Object { Write-Host $_ -ForegroundColor DarkRed }
                Write-Host "--- End Build Output ---" -ForegroundColor Red
            }
            
            $script:FailCount++
            return $false
        }
    }
    finally {
        # Cleanup
        if (Test-Path $tempOutput) {
            Remove-Item -Path $tempOutput -Recurse -Force -ErrorAction SilentlyContinue
        }
        if (Test-Path $logFile) {
            Remove-Item -Path $logFile -Force -ErrorAction SilentlyContinue
        }
    }
}

#####################################################################
# Main Execution
#####################################################################

function Main {
    Write-Header
    
    Write-ColoredMessage "Starting .NET project packaging..." -Level Info
    
    # Check prerequisites
    if (-not (Test-DotNetInstalled)) {
        exit 1
    }
    
    # Get project root
    $scriptDir = Split-Path -Parent $PSCommandPath
    $projectRoot = Split-Path -Parent $scriptDir
    
    # Set output directory relative to script location if not provided
    if ([string]::IsNullOrEmpty($OutputDir)) {
        $script:OutputDir = Join-Path -Path $scriptDir -ChildPath "manual\artifacts"
    }
    else {
        $script:OutputDir = $OutputDir
    }
    
    Write-ColoredMessage "Project root: $projectRoot" -Level Info
    Write-ColoredMessage "Output directory: $script:OutputDir" -Level Info
    
    # Create output directory
    $outputPath = $script:OutputDir
    if (-not (Test-Path $outputPath)) {
        New-Item -ItemType Directory -Path $outputPath -Force | Out-Null
    }
    
    $packagesFile = Join-Path -Path $outputPath -ChildPath "packages.txt"
    if (Test-Path $packagesFile) {
        Remove-Item $packagesFile -Force
    }
    
    # Find all .csproj files
    Write-ColoredMessage "Searching for .csproj files..." -Level Info
    
    $csprojFiles = Get-ChildItem -Path $projectRoot -Filter "*.csproj" -Recurse | Where-Object {
        $_.FullName -notmatch '\\obj\\|\\bin\\|\\.git\\|\\node_modules\\'
    }
    
    if ($csprojFiles.Count -eq 0) {
        Write-ColoredMessage "No .csproj files found in $projectRoot" -Level Error
        exit 1
    }
    
    Write-ColoredMessage "Found $($csprojFiles.Count) .csproj file(s)" -Level Info
    
    # Process each project
    foreach ($csproj in $csprojFiles) {
        Invoke-ProjectPublish -CsprojPath $csproj.FullName
    }
    
    # Summary
    Write-Host ""
    Write-Host "=========================================" -ForegroundColor Blue
    Write-ColoredMessage "Packaging complete!" -Level Success
    Write-ColoredMessage "  ├─ Successful: $script:SuccessCount" -Level Info
    if ($script:FailCount -gt 0) {
        Write-ColoredMessage "  ├─ Failed: $script:FailCount" -Level Warning
    }
    Write-ColoredMessage "  └─ Output directory: $outputPath" -Level Info
    
    if (Test-Path $packagesFile) {
        Write-Host ""
        Write-ColoredMessage "Created packages:" -Level Info
        Get-Content $packagesFile | ForEach-Object {
            Write-Host "  • $(Split-Path -Leaf $_)" -ForegroundColor Cyan
        }
    }
    Write-Host "=========================================" -ForegroundColor Blue
    
    # Exit with error if any failed
    if ($script:FailCount -gt 0) {
        exit 1
    }
}

# Run main function
try {
    Main
}
catch {
    Write-ColoredMessage "An unexpected error occurred: $_" -Level Error
    Write-ColoredMessage $_.ScriptStackTrace -Level Error
    exit 1
}
