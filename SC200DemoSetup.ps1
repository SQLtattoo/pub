# SC-200 Demo Environment Setup Script
# This script runs on each VM during deployment to set up demo capabilities
# Run as Administrator automatically by Azure VM extension

Write-Host "SC-200 Demo VM Setup Starting..." -ForegroundColor Green

# Install IIS Web Server
Write-Host "Installing IIS Web Server..." -ForegroundColor Yellow
Install-WindowsFeature -name Web-Server -IncludeManagementTools

# Create test user for brute force demos
Write-Host "Creating test user account..." -ForegroundColor Yellow
try {
    New-LocalUser -Name 'testuser' -Password (ConvertTo-SecureString 'TempPassword123!' -AsPlainText -Force) -Description 'Test user for brute force demos'
    Write-Host "✅ Test user 'testuser' created successfully" -ForegroundColor Green
} catch {
    Write-Host "⚠️ Test user might already exist" -ForegroundColor Yellow
}

# Create demo directory
Write-Host "Creating SC-200 demo directory..." -ForegroundColor Yellow
New-Item -Path "C:\SC200Demo" -ItemType Directory -Force

# Create VM Threat Simulation Script
Write-Host "Creating VM threat simulation script..." -ForegroundColor Yellow

$vmThreatSimContent = @'
# PowerShell script to run ON the target VMs to generate internal security events
# This script should be executed on the deployed VMs as Administrator

param(
    [Parameter(Mandatory = $false)]
    [int]$FailedLoginCount = 10,
    
    [Parameter(Mandatory = $false)]
    [int]$ServiceCreationCount = 5,
    
    [Parameter(Mandatory = $false)]
    [switch]$CreateMalwareTest
)

# Must be run as Administrator
if (-NOT ([Security.Principal.WindowsPrincipal] [Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole] "Administrator")) {
    Write-Error "This script requires Administrator privileges. Please run as Administrator."
    exit 1
}

Write-Host "SC-200 VM-Based Threat Simulation" -ForegroundColor Red
Write-Host "=================================" -ForegroundColor Red
Write-Host "This script generates security events directly on the VM" -ForegroundColor Yellow
Write-Host ""

# Function to generate failed login events locally
function Generate-FailedLoginEvents {
    param([int]$Count)
    
    Write-Host "🔴 Generating $Count failed login events locally..." -ForegroundColor Red
    
    # Generate failed logon attempts using existing test user
    for ($i = 1; $i -le $Count; $i++) {
        $randomUser = Get-Random -InputObject @("hacker$i", "admin$i", "guest$i", "test$i")
        $wrongPassword = "WrongPassword$i!"
        
        Write-Host "  Attempt $i`: Simulating failed login for user '$randomUser'" -ForegroundColor Yellow
        
        # Use runas to simulate failed authentication (generates Event 4625)
        try {
            $processInfo = New-Object System.Diagnostics.ProcessStartInfo
            $processInfo.FileName = "runas.exe"
            $processInfo.Arguments = "/user:$randomUser `"cmd.exe /c echo test`""
            $processInfo.RedirectStandardInput = $true
            $processInfo.UseShellExecute = $false
            $processInfo.CreateNoWindow = $true
            
            $process = New-Object System.Diagnostics.Process
            $process.StartInfo = $processInfo
            $process.Start()
            
            # Send wrong password
            $process.StandardInput.WriteLine($wrongPassword)
            $process.StandardInput.Close()
            
            # Wait briefly then kill
            Start-Sleep -Milliseconds 500
            if (-not $process.HasExited) {
                $process.Kill()
            }
            
        } catch {
            # Expected to fail - this generates the security event
        }
        
        Start-Sleep -Seconds 1
    }
    
    Write-Host "✅ Failed login event generation completed" -ForegroundColor Green
}

# Function to create suspicious services
function Generate-SuspiciousServiceEvents {
    param([int]$Count)
    
    Write-Host "🔴 Creating $Count suspicious service events..." -ForegroundColor Red
    
    for ($i = 1; $i -le $Count; $i++) {
        $serviceName = "SC200DemoService$i"
        $servicePath = "C:\temp\demo_service_$i.exe"
        
        Write-Host "  Creating demo service: $serviceName" -ForegroundColor Yellow
        
        try {
            # Create demo directory
            New-Item -Path "C:\temp" -ItemType Directory -Force -ErrorAction SilentlyContinue
            
            # Create fake executable file
            "This is a simulated service executable for SC-200 demo purposes" | Out-File -FilePath $servicePath -Encoding ASCII
            
            # Create the service (this generates Event ID 7045)
            New-Service -Name $serviceName -BinaryPathName $servicePath -Description "SC-200 demo service for event generation" -StartupType Manual
            
            Write-Host "    ✅ Service '$serviceName' created (Event 7045 generated)" -ForegroundColor Green
            
            # Immediately remove the service and cleanup
            Start-Sleep -Seconds 2
            Remove-Service -Name $serviceName -Force
            Remove-Item -Path $servicePath -Force -ErrorAction SilentlyContinue
            
            Write-Host "    🧹 Cleaned up service '$serviceName'" -ForegroundColor Yellow
            
        } catch {
            Write-Host "    ❌ Failed to create service: $($_.Exception.Message)" -ForegroundColor Red
        }
        
        Start-Sleep -Seconds 1
    }
    
    Write-Host "✅ Suspicious service event generation completed" -ForegroundColor Green
}

# Function to create EICAR test files
function Generate-MalwareEvents {
    Write-Host "🔴 Creating EICAR test files for malware detection..." -ForegroundColor Red
    
    # EICAR test string (harmless test signature)
    $eicarString = 'X5O!P%@AP[4\PZX54(P^)7CC)7}$EICAR-STANDARD-ANTIVIRUS-TEST-FILE!$H+H*'
    
    for ($i = 1; $i -le 3; $i++) {
        $testFile = "$env:TEMP\eicar_demo_$i.txt"
        
        Write-Host "  Creating EICAR test file: $testFile" -ForegroundColor Yellow
        
        try {
            $eicarString | Out-File -FilePath $testFile -Encoding ASCII -NoNewline
            Write-Host "    ✅ EICAR file created (should be detected by Windows Defender)" -ForegroundColor Green
            
            # Give antivirus time to detect
            Start-Sleep -Seconds 3
            
            # Try to clean up (may have already been quarantined)
            if (Test-Path $testFile) {
                Remove-Item $testFile -Force -ErrorAction SilentlyContinue
                Write-Host "    🧹 Cleaned up test file" -ForegroundColor Yellow
            } else {
                Write-Host "    🛡️ File was quarantined by antivirus (expected behavior)" -ForegroundColor Green
            }
            
        } catch {
            Write-Host "    ✅ File creation blocked by antivirus (expected behavior)" -ForegroundColor Green
        }
        
        Start-Sleep -Seconds 2
    }
    
    Write-Host "✅ Malware detection test completed" -ForegroundColor Green
}

# Main execution
Write-Host "Starting VM-based threat simulation..." -ForegroundColor Cyan
Write-Host "VM: $env:COMPUTERNAME" -ForegroundColor Cyan
Write-Host ""

# Generate events
Generate-FailedLoginEvents -Count $FailedLoginCount
Write-Host ""

Generate-SuspiciousServiceEvents -Count $ServiceCreationCount
Write-Host ""

if ($CreateMalwareTest) {
    Generate-MalwareEvents
    Write-Host ""
}

Write-Host "✅ VM-based threat simulation completed!" -ForegroundColor Green
Write-Host ""
Write-Host "🔍 Check the following for generated events:" -ForegroundColor Yellow
Write-Host "   • Event Viewer → Windows Logs → Security (Events 4625, 4728)" -ForegroundColor Cyan
Write-Host "   • Event Viewer → Windows Logs → System (Event 7045)" -ForegroundColor Cyan
Write-Host "   • Windows Defender → Protection History" -ForegroundColor Cyan
Write-Host "   • Microsoft Sentinel → Logs (SecurityEvent table)" -ForegroundColor Cyan
Write-Host ""
Write-Host "⏱️  Events should appear in Sentinel within 5-10 minutes" -ForegroundColor Yellow
'@

# Write the VM threat simulation script to the demo directory
$vmThreatSimContent | Out-File -FilePath "C:\SC200Demo\vmThreatSim.ps1" -Encoding UTF8
Write-Host "✅ VM threat simulation script created at C:\SC200Demo\vmThreatSim.ps1" -ForegroundColor Green

# Create a simple README for the demo directory
$readmeContent = @'
# SC-200 Demo Files

This directory contains scripts for generating security events for demonstration purposes.

## Available Scripts

### vmThreatSim.ps1
Generates internal security events directly on this VM.

Usage (run as Administrator):
```powershell
.\vmThreatSim.ps1 -FailedLoginCount 10 -ServiceCreationCount 5 -CreateMalwareTest
```

This will generate:
- Failed login events (Event ID 4625)
- Suspicious service creation events (Event ID 7045) 
- EICAR test files for malware detection

## Demo Flow
1. Run the script as Administrator
2. Check Event Viewer for generated events
3. Verify events appear in Microsoft Sentinel (5-10 minutes delay)
4. Show correlation in Microsoft Defender XDR portal

## Notes
- All generated events are for demonstration purposes only
- Services and files are automatically cleaned up after creation
- EICAR test files are harmless antivirus test signatures
'@

$readmeContent | Out-File -FilePath "C:\SC200Demo\README.md" -Encoding UTF8
Write-Host "✅ Demo README created at C:\SC200Demo\README.md" -ForegroundColor Green

# Create Windows Defender exclusion for demo directory to prevent interference with demos
Write-Host "Adding Windows Defender exclusion for demo directory..." -ForegroundColor Yellow
try {
    Add-MpPreference -ExclusionPath "C:\SC200Demo" -Force
    Write-Host "✅ Windows Defender exclusion added for C:\SC200Demo" -ForegroundColor Green
} catch {
    Write-Host "⚠️ Could not add Defender exclusion (this may be expected in some environments)" -ForegroundColor Yellow
}

# Set appropriate permissions on demo directory
Write-Host "Setting permissions on demo directory..." -ForegroundColor Yellow
try {
    icacls "C:\SC200Demo" /grant "Users:(F)" /T
    Write-Host "✅ Demo directory permissions configured" -ForegroundColor Green
} catch {
    Write-Host "⚠️ Could not modify directory permissions" -ForegroundColor Yellow
}

Write-Host ""
Write-Host "✅ SC-200 Demo VM Setup Complete!" -ForegroundColor Green
Write-Host "Demo scripts are available at: C:\SC200Demo\" -ForegroundColor Cyan
Write-Host "Next steps:" -ForegroundColor Yellow
Write-Host "  1. Onboard this VM to Microsoft Defender for Endpoint" -ForegroundColor Cyan
Write-Host "  2. Run .\vmThreatSim.ps1 as Administrator to generate events" -ForegroundColor Cyan
Write-Host "  3. Check events in Sentinel and MDE portals" -ForegroundColor Cyan
