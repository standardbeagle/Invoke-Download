# Installation Guide for Invoke-Download

## Quick Start

Choose one of the following installation methods based on your needs.

## Method 1: User Installation (Recommended)

This installs the module for the current user only. No admin rights required.

```powershell
# Create user modules directory if it doesn't exist
$modulePath = "$env:USERPROFILE\Documents\PowerShell\Modules\Invoke-Download"
New-Item -Path $modulePath -ItemType Directory -Force

# Copy module files
Copy-Item "C:\Users\andyb\work\dl-invoke\*" -Destination $modulePath -Recurse -Force

# Verify installation
Get-Module -ListAvailable -Name Invoke-Download

# Import the module
Import-Module Invoke-Download

# Test the installation
Get-Command -Module Invoke-Download
```

## Method 2: System-Wide Installation

This installs the module for all users. Requires administrator privileges.

```powershell
# Run PowerShell as Administrator, then:

# Create system modules directory
$modulePath = "$env:ProgramFiles\PowerShell\Modules\Invoke-Download"
New-Item -Path $modulePath -ItemType Directory -Force

# Copy module files
Copy-Item "C:\Users\andyb\work\dl-invoke\*" -Destination $modulePath -Recurse -Force

# Verify installation
Get-Module -ListAvailable -Name Invoke-Download

# Import the module
Import-Module Invoke-Download
```

## Method 3: Development/Temporary Use

Import directly from the source directory without installation.

```powershell
# Import for current session only
Import-Module "C:\Users\andyb\work\dl-invoke\Invoke-Download.psd1"

# Verify
Get-Command Invoke-Download
```

## Auto-Load on PowerShell Startup

To automatically load the module when PowerShell starts:

### For Windows PowerShell (5.1)

```powershell
# Open profile in notepad
notepad $PROFILE

# Add this line to the file:
Import-Module Invoke-Download

# Save and close notepad

# Reload profile
. $PROFILE
```

### For PowerShell Core (7+)

```powershell
# Open profile in notepad
notepad $PROFILE

# Add this line to the file:
Import-Module Invoke-Download

# Save and close notepad

# Reload profile
. $PROFILE
```

## Verification Steps

After installation, verify everything works:

```powershell
# Check module is available
Get-Module -ListAvailable -Name Invoke-Download

# Import module
Import-Module Invoke-Download

# View help
Get-Help Invoke-Download

# View detailed help with examples
Get-Help Invoke-Download -Full

# Test with a simple download
Invoke-Download -Uri "https://httpbin.org/uuid" -Destination "$env:TEMP\test.txt" -Verbose
```

## Optional Dependencies

### For SCP Support

Install the Posh-SSH module:

```powershell
# Install for current user
Install-Module -Name Posh-SSH -Scope CurrentUser

# Or install for all users (requires admin)
Install-Module -Name Posh-SSH -Scope AllUsers
```

### For HTTP/3 Support

Requirements:
- **PowerShell 7.0 or higher**
- **.NET 6.0 SDK or higher**
- **Windows 11 or Windows Server 2022 or higher**

Check your versions:

```powershell
# Check PowerShell version
$PSVersionTable.PSVersion

# Check .NET version (if installed)
dotnet --version
```

To install PowerShell 7:

```powershell
# Using winget (Windows 10+)
winget install Microsoft.PowerShell

# Or download from: https://github.com/PowerShell/PowerShell/releases
```

## Uninstallation

### Remove User Installation

```powershell
$modulePath = "$env:USERPROFILE\Documents\PowerShell\Modules\Invoke-Download"
Remove-Item -Path $modulePath -Recurse -Force
```

### Remove System Installation

```powershell
# Requires administrator privileges
$modulePath = "$env:ProgramFiles\PowerShell\Modules\Invoke-Download"
Remove-Item -Path $modulePath -Recurse -Force
```

### Remove from Profile

Edit your PowerShell profile and remove the `Import-Module Invoke-Download` line:

```powershell
notepad $PROFILE
```

## Troubleshooting

### Module Not Found After Installation

```powershell
# Check PSModulePath environment variable
$env:PSModulePath -split ';'

# Manually add module path if needed
$env:PSModulePath += ";$env:USERPROFILE\Documents\PowerShell\Modules"

# Or permanently (requires new session)
[Environment]::SetEnvironmentVariable("PSModulePath", 
    $env:PSModulePath + ";$env:USERPROFILE\Documents\PowerShell\Modules",
    [EnvironmentVariableTarget]::User)
```

### Execution Policy Errors

If you get "script cannot be loaded because running scripts is disabled":

```powershell
# Check current policy
Get-ExecutionPolicy

# Set for current user (recommended)
Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser

# Or for current process only (temporary)
Set-ExecutionPolicy -ExecutionPolicy Bypass -Scope Process
```

### Import Errors

```powershell
# Try importing with detailed error information
Import-Module Invoke-Download -Verbose -ErrorAction Stop

# Check for syntax errors
Test-ModuleManifest "C:\Users\andyb\work\dl-invoke\Invoke-Download.psd1"
```

## Updating the Module

To update to a newer version:

```powershell
# Remove old version
Remove-Module Invoke-Download -ErrorAction SilentlyContinue

# Delete old files
$modulePath = "$env:USERPROFILE\Documents\PowerShell\Modules\Invoke-Download"
Remove-Item -Path $modulePath -Recurse -Force

# Install new version (repeat installation steps)
```

## Support

For issues or questions:
1. Check the README.md for usage examples
2. Use `Get-Help Invoke-Download -Full` for detailed documentation
3. Open an issue on GitHub (if available)
