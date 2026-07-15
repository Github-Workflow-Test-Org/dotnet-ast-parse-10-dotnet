#!/bin/sh

#####################################################################
# Veracode Manual Package Script for .NET Projects
# 
# This script detects SelfContained and PublishSelfContained properties
# in .csproj files and executes dotnet publish with appropriate overrides
# to ensure framework-dependent deployment.
#
# POSIX-compatible version (works with sh and bash)
#####################################################################

set -e  # Exit on error

# Configuration (OUTPUT_DIR will be set relative to script location in main())
OUTPUT_DIR="${OUTPUT_DIR:-}"
CONFIGURATION="${CONFIGURATION:-Debug}"
FRAMEWORK="${FRAMEWORK:-}"

echo "======================================="
echo "Veracode .NET Manual Package Script"
echo "======================================="
echo ""

# Function to print messages
log_info() {
    echo "[INFO] $1"
}

log_warn() {
    echo "[WARN] $1"
}

log_error() {
    echo "[ERROR] $1" >&2
}

# Function to check if dotnet is installed
check_dotnet_installed() {
    if ! command -v dotnet >/dev/null 2>&1; then
        log_error "dotnet CLI is not installed or not in PATH"
        exit 1
    fi
    log_info "dotnet CLI found: $(dotnet --version)"
}

# Function to check if a .csproj has SelfContained=true
check_self_contained() {
    csproj_file="$1"
    
    if grep -q "<SelfContained>true</SelfContained>" "$csproj_file" 2>/dev/null; then
        echo "true"
    else
        echo "false"
    fi
}

# Function to check if a .csproj has PublishSelfContained=true
check_publish_self_contained() {
    csproj_file="$1"
    
    if grep -q "<PublishSelfContained>true</PublishSelfContained>" "$csproj_file" 2>/dev/null; then
        echo "true"
    else
        echo "false"
    fi
}

# Function to extract target framework from .csproj
get_target_framework() {
    csproj_file="$1"
    
    # Try to get TargetFramework (singular)
    framework=$(grep -oE '<TargetFramework>[^<]+' "$csproj_file" 2>/dev/null | head -1 | sed 's/<TargetFramework>//')
    
    # If not found, try TargetFrameworks (plural) and get the first one
    if [ -z "$framework" ]; then
        framework=$(grep -oE '<TargetFrameworks>[^<]+' "$csproj_file" 2>/dev/null | head -1 | sed 's/<TargetFrameworks>//' | cut -d';' -f1)
    fi
    
    echo "$framework"
}

# Function to determine if project is a test project
is_test_project() {
    csproj_file="$1"
    
    # Check for common test project indicators
    if grep -qE "<IsTestProject>true</IsTestProject>|<PackageReference.*xunit|<PackageReference.*nunit|<PackageReference.*MSTest" "$csproj_file" 2>/dev/null; then
        echo "true"
    else
        echo "false"
    fi
}

# Function to build dotnet publish command
build_publish_command() {
    csproj_file="$1"
    output_path="$2"
    has_self_contained="$3"
    has_publish_self_contained="$4"
    framework="$5"
    
    # Base command
    cmd="dotnet publish \"$csproj_file\""
    cmd="$cmd --configuration $CONFIGURATION"
    cmd="$cmd --output \"$output_path\""
    
    # Always add --self-contained false
    cmd="$cmd --self-contained false"
    
    # Add framework if specified or detected
    if [ -n "$framework" ]; then
        cmd="$cmd --framework $framework"
    fi
    
    # Add standard Veracode flags
    cmd="$cmd -p:BlazorEnableCompression=false"
    cmd="$cmd -p:PublishReadyToRun=false"
    cmd="$cmd -p:PublishSingleFile=false"
    cmd="$cmd -p:PublishTrimmed=false"
    cmd="$cmd -p:PublishAot=false"
    cmd="$cmd -p:SatelliteResourceLanguages='en'"
    cmd="$cmd -p:TrimmerRemoveSymbols=false"
    cmd="$cmd -p:TreatWarningsAsErrors=false"
    cmd="$cmd -p:UseAppHost=false"
    
    # Override SelfContained if it's set to true in project file
    if [ "$has_self_contained" = "true" ]; then
        cmd="$cmd -p:SelfContained=false"
        log_warn "  ├─ Detected <SelfContained>true</SelfContained> - adding override"
    fi
    
    # Override PublishSelfContained if it's set to true in project file
    if [ "$has_publish_self_contained" = "true" ]; then
        cmd="$cmd -p:PublishSelfContained=false"
        log_warn "  ├─ Detected <PublishSelfContained>true</PublishSelfContained> - adding override"
    fi
    
    echo "$cmd"
}

# Function to create zip from published output
create_zip_archive() {
    publish_dir="$1"
    project_name="$2"
    output_dir="$3"
    
    zip_name="veracode-auto-pack-${project_name}-dotnet.zip"
    zip_path="${output_dir}/${zip_name}"
    
    log_info "Creating archive: $zip_name"
    
    # Create zip excluding unnecessary files
    cd "$publish_dir"
    zip -q -r "$zip_path" . \
        -x "*.resources.dll" \
        -x "*/runtimes/*" \
        -x "*/wwwroot/*" \
        -x "*/roslyn/*" \
        -x "*/CodeCoverage/*"
    
    if [ $? -eq 0 ]; then
        size=$(du -h "$zip_path" | cut -f1)
        log_info "  ├─ Created: $zip_name ($size)"
        echo "$zip_path"
    else
        log_error "  └─ Failed to create zip"
        echo ""
    fi
}

# Function to process a single .csproj file
process_csproj() {
    csproj_file="$1"
    
    csproj_dir=$(dirname "$csproj_file")
    csproj_name=$(basename "$csproj_file" .csproj)
    
    echo ""
    log_info "Processing: $csproj_file"
    
    # Check if it's a test project
    if [ "$(is_test_project "$csproj_file")" = "true" ]; then
        log_warn "  └─ Skipping test project"
        return 0
    fi
    
    # Check for self-contained properties
    has_self_contained=$(check_self_contained "$csproj_file")
    has_publish_self_contained=$(check_publish_self_contained "$csproj_file")
    
    # Get target framework
    target_framework="${FRAMEWORK}"
    if [ -z "$target_framework" ]; then
        target_framework=$(get_target_framework "$csproj_file")
    fi
    
    if [ -n "$target_framework" ]; then
        log_info "  ├─ Target Framework: $target_framework"
    fi
    
    # Create temporary output directory
    temp_output=$(mktemp -d)
    
    # Build the publish command
    publish_cmd=$(build_publish_command "$csproj_file" "$temp_output" "$has_self_contained" "$has_publish_self_contained" "$target_framework")
    
    log_info "  ├─ Publishing project..."
    
    # Execute the command
    if eval "$publish_cmd" > "/tmp/dotnet_publish_$.log" 2>&1; then
        log_info "  ├─ Publish successful"
        
        # Create zip archive
        zip_file=$(create_zip_archive "$temp_output" "$csproj_name" "$OUTPUT_DIR")
        
        if [ -n "$zip_file" ]; then
            log_info "  └─ Package ready: $(basename "$zip_file")"
            echo "$zip_file" >> "$OUTPUT_DIR/packages.txt"
        fi
    else
        log_error "  └─ Publish failed"
        log_error "      Check log: /tmp/dotnet_publish_$.log"
        cat "/tmp/dotnet_publish_$.log"
        rm -rf "$temp_output"
        return 1
    fi
    
    # Cleanup
    rm -rf "$temp_output"
    rm -f "/tmp/dotnet_publish_$.log"
}

# Main execution
main() {
    log_info "Starting .NET project packaging..."
    
    # Check prerequisites
    check_dotnet_installed
    
    # Get project root (parent of .veracode directory)
    SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
    PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"
    
    # Set OUTPUT_DIR relative to script location if not set by user
    if [ -z "$OUTPUT_DIR" ]; then
        OUTPUT_DIR="$SCRIPT_DIR/manual/artifacts"
    fi
    
    log_info "Project root: $PROJECT_ROOT"
    log_info "Output directory: $OUTPUT_DIR"
    
    # Create output directory structure
    mkdir -p "$OUTPUT_DIR"
    rm -f "$OUTPUT_DIR/packages.txt"
    
    # Find all .csproj files
    log_info "Searching for .csproj files..."
    
    temp_find_file=$(mktemp)
    find "$PROJECT_ROOT" -name "*.csproj" \
        -not -path "*/obj/*" \
        -not -path "*/bin/*" \
        -not -path "*/.git/*" \
        -not -path "*/node_modules/*" > "$temp_find_file"
    
    csproj_count=$(wc -l < "$temp_find_file" | tr -d ' ')
    
    if [ "$csproj_count" -eq 0 ]; then
        log_error "No .csproj files found in $PROJECT_ROOT"
        rm -f "$temp_find_file"
        exit 1
    fi
    
    log_info "Found $csproj_count .csproj file(s)"
    
    # Process each .csproj file
    success_count=0
    fail_count=0
    
    while IFS= read -r csproj; do
        if [ -n "$csproj" ]; then
            if process_csproj "$csproj"; then
                success_count=$((success_count + 1))
            else
                fail_count=$((fail_count + 1))
            fi
        fi
    done < "$temp_find_file"
    
    rm -f "$temp_find_file"
    
    # Summary
    echo ""
    echo "======================================="
    log_info "Packaging complete!"
    log_info "  ├─ Successful: $success_count"
    if [ $fail_count -gt 0 ]; then
        log_warn "  ├─ Failed: $fail_count"
    fi
    log_info "  └─ Output directory: $OUTPUT_DIR"
    
    if [ -f "$OUTPUT_DIR/packages.txt" ]; then
        echo ""
        log_info "Created packages:"
        while IFS= read -r package; do
            if [ -n "$package" ]; then
                echo "  • $(basename "$package")"
            fi
        done < "$OUTPUT_DIR/packages.txt"
    fi
    echo "======================================="
    
    # Exit with error if any failed
    if [ $fail_count -gt 0 ]; then
        exit 1
    fi
}

# Run main function
main "$@"
