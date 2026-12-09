<#
.SYNOPSIS
    Remove explicitly specified members from the local Administrators group.
.DESCRIPTION
    Requires the caller to name each member to remove. The script never removes
    members automatically based on discovery alone. Built-in Administrator and
    well-known SYSTEM identities are protected. Use -WhatIf to preview changes.
    Run elevated. Validate the impact of removing domain groups before execution.
.PARAMETER Member
    One or more exact local group member names (DOMAIN\user or COMPUTER\user).
.PARAMETER GroupName
    Local group name. Defaults to the localized Administrators group resolved by SID.
.EXAMPLE
    .\LocalAdmin-Removal.ps1 -Member 'CONTOSO\FormerAdmin' -WhatIf
.EXAMPLE
    .\LocalAdmin-Removal.ps1 -Member 'CONTOSO\FormerAdmin' -Confirm
#>
[CmdletBinding(SupportsShouldProcess=$true,ConfirmImpact='High')]
param(
    [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string[]]$Member,
    [string]$GroupName
)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
try{
    if(-not(Get-Command Get-LocalGroupMember -ErrorAction SilentlyContinue)){throw 'LocalAccounts cmdlets are unavailable on this system.'}
    $adminGroup=if($GroupName){Get-LocalGroup -Name $GroupName -ErrorAction Stop}else{Get-LocalGroup | Where-Object {$_.SID.Value -match '-544$'} | Select-Object -First 1}
    if(-not $adminGroup){throw 'Could not resolve the local Administrators group.'}
    $current=Get-LocalGroupMember -Group $adminGroup.Name -ErrorAction Stop
    $currentIdentity=[System.Security.Principal.WindowsIdentity]::GetCurrent()
    $protectedSids=@('S-1-5-18','S-1-5-19','S-1-5-20',$currentIdentity.User.Value)
    if($currentIdentity.Groups){$protectedSids+=@($currentIdentity.Groups | ForEach-Object { $_.Value })}
    foreach($name in $Member){
        $match=@($current|Where-Object {$_.Name -ieq $name})
        if(-not $match){Write-Warning "Member '$name' is not present in '$($adminGroup.Name)'; skipping.";continue}
        foreach($entry in $match){
            if($entry.SID.Value -in $protectedSids -or $entry.SID.Value -match '-500
                Write-Warning "Protected identity '$($entry.Name)' was not removed.";continue
            }
            if($PSCmdlet.ShouldProcess($entry.Name,"Remove from local group '$($adminGroup.Name)'")){
                Remove-LocalGroupMember -Group $adminGroup.Name -Member $entry.Name -Confirm:$false -ErrorAction Stop
                [pscustomobject]@{Member=$entry.Name;Group=$adminGroup.Name;Removed=$true;Error=$null}
            }
        }
    }
}catch{Write-Error "Local administrator removal failed: $($_.Exception.Message)";throw}
){
                Write-Warning "Protected identity '$($entry.Name)' was not removed.";continue
            }
            if($PSCmdlet.ShouldProcess($entry.Name,"Remove from local group '$($adminGroup.Name)'")){
                Remove-LocalGroupMember -Group $adminGroup.Name -Member $entry.Name -Confirm:$false -ErrorAction Stop
                [pscustomobject]@{Member=$entry.Name;Group=$adminGroup.Name;Removed=$true;Error=$null}
            }
        }
    }
}catch{Write-Error "Local administrator removal failed: $($_.Exception.Message)";throw}
