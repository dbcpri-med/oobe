<#
.SYNOPSIS
    Registers the machine it runs on with Windows Autopilot, from the OOBE
    command prompt, quietly enough to put in front of a new hire.

.DESCRIPTION
    A wrapper around Get-WindowsAutopilotInfo -Online. It exists because the
    raw three-command sequence is the wrong shape for an end user:

      Set-ExecutionPolicy bypass
      Install-Script get-windowsautopilotinfo
      get-windowsautopilotinfo -online

    Run by hand, that sequence shows a new hire four things they should not
    have to reason about -- a "NuGet provider is required" prompt, an
    "untrusted repository" prompt, and then, AFTER the registration has
    already succeeded, several lines of red error text.

    That red text is cosmetic and is the main reason this script exists.
    Get-WindowsAutoPilotInfo.ps1 finishes its import, then re-reads the
    record it has just created:

        $device = Get-AutopilotDevice -id $_.state.deviceRegistrationId

    Microsoft Graph has not replicated the new record yet, so the read
    returns NotFound and the script writes a terminating-looking error --
    then prints "All devices synced" and exits normally. The registration
    worked. Observed on PW040LXQ, 2026-11-24: Autopilot devices went 98 to
    99, the device picked up a ZTDid, joined the dynamic device group and
    moved to profileStatus "pending", all while that error was on screen.

    This script installs the NuGet provider and trusts PSGallery up front so
    neither prompt appears, captures every output stream, and prints exactly
    one of two things: a green "DONE. This laptop is registered." or a yellow
    failure block with the whole captured output for the user to photograph.

    AFTER A GREEN RESULT IT RESTARTS THE LAPTOP ITSELF
    Registration is not the end. Intune still has to assign a deployment
    profile, and a laptop restarted before that lands in ordinary Windows
    setup instead of the organisation's. On the one measured run (PW040LXQ,
    2026-12-01) that took 11 minutes 15 seconds after the import was
    accepted -- about ten minutes after the green message appeared.

    So on green the script asks Windows to restart in -RestartDelayMinutes
    (default 20), shows a countdown, and tells the user to leave the laptop
    alone. The restart is scheduled with Windows (shutdown /r /t) rather
    than run by the script at the end of its own wait, so it still happens
    if the user closes the window or clicks in it and freezes the output.
    Twenty minutes is a margin over ONE measurement, not a guarantee.

    The script does not check the assignment itself: the user's role is not
    known to be able to read it. Check-ProfileAssignment.ps1 is the IT-side
    check.

    To cancel the restart, do BOTH, in this order:
      1. Close this window (or press Ctrl+C in it). Otherwise the script
         forces a restart of its own a minute after the countdown ends.
      2. Type:  shutdown /a
    Either step alone leaves a restart coming.

    WHO CAN RUN IT
    A standard user, provided their account is in a group assigned the
    custom Intune role "Autopilot - End User Enroll". No Intune Administrator
    and no local admin rights are needed. Note that whether the role is what
    permits this is UNCONFIRMED -- see LIMITATIONS.

.PARAMETER GroupTag
    Optional Autopilot group tag. Get-WindowsAutopilotInfo -Online sets none
    by default; the house convention is the primary user's username, e.g.
    JDOE. Untested here -- see LIMITATIONS.

.PARAMETER RestartDelayMinutes
    Minutes to wait after a green result before the laptop restarts.
    Default 20. 0 restarts at once.

.PARAMETER NoRestart
    Do not restart after a green result. For IT testing. The one-line
    fetch cannot pass parameters, so an end user always gets the restart.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File D:\Register-Device.ps1

    From the OOBE command prompt (Shift+F10), with the script on a USB stick.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File D:\Register-Device.ps1 -GroupTag JDOE

.NOTES
    UNVERIFIED -- THIS SCRIPT HAS NEVER BEEN RUN ON A REAL MACHINE.
    The three commands it wraps are proven (PW040LXQ, 2026-11-24, run by
    hand). This wrapper around them is not. Prove it on one wipe before
    putting it in front of anyone.

    Specifically unproven:
      - Whether Install-Script puts Get-WindowsAutopilotInfo on the PATH of
        the same session that then calls it. If it does not, the call fails
        and the yellow block appears despite nothing being wrong with the
        registration path. A full path would be the fix.
      - The -GroupTag passthrough.
      - Whether the Intune role is doing anything at all. The one successful
        end-user run used an account that was already in a role member group,
        so the test could not distinguish "the role permitted it" from
        "Windows Autopilot self-registration needs no Intune role".

    TEST WIPE 2026-12-01 (PW040LXQ) -- WHAT IT SETTLED, AND WHAT IT DID NOT
    The warning above is left as written. The revision BEFORE this one was
    run on real hardware that day and reached green once (12:15, as a
    test account in a role member group); the laptop was restarted at assignedUnkownSyncState
    and showed the Pri-Med sign-in page. THIS revision -- the full-path
    call, the contained failure path and the restart countdown -- has NOT
    been run on a real machine. Prove it on one wipe.

    That run answered two of the three questions above:
      - PATH: Install-Script adds the Scripts folder to the session PATH
        only the FIRST time it runs on a machine. Every later run failed
        with CommandNotFoundException. Fixed here by calling the installed
        file by full path.
      - The role IS required. An account in none of the role's member
        groups got 403 Forbidden from Add-AutopilotImportedDevice.
    Still unproven: the -GroupTag passthrough.

    It also found that a failed import killed this wrapper outright. The
    WindowsAutopilotIntune functions do "Write-Error ...; break", and a
    break with no enclosing loop unwinds every caller, so the raw output
    reached the user with no yellow block and no pause. Fixed here by
    running the tool inside a one-pass loop.

    Specifically unproven in this revision:
      - How "shutdown /r /t <seconds>" behaves at the OOBE screen: whether
        it shows a dialog over setup, and whether it survives the laptop
        sleeping.
      - The countdown rendering in the OOBE console.
      - (Answered 2026-12-01, third run: NO.) Windows puts up its own
        "You're about to be signed out ... Windows will shut down in 10
        minutes" box 10 minutes before a scheduled restart. On Windows 11
        build 26200 it does NOT show the /c message. The time it shows
        comes from the laptop's clock, which at OOBE was 3 hours behind
        Eastern. The green screen text and the email do the explaining.
      - Switching QuickEdit off (below). Found on the re-test the same
        afternoon: the hire has to click into the window to type, a click
        while it runs pauses all output, and the window sat on the intro
        text for ten minutes after the profile was assigned -- so the
        restart, which is scheduled after the green text prints, was never
        scheduled. Esc released it. The fix is unrun on Windows.
      - Everything above on Windows PowerShell 5.1. The logic was exercised
        with stubs under PowerShell 7 on macOS only.
      - Unexplained from the test: the first launch with
        "powershell -ExecutionPolicy Bypass -File D:\Register-Device.ps1"
        reported that running scripts is disabled.

    Requires a network connection and an interactive sign-in with a work
    account. OOBE has no clipboard, so whatever invokes this has to be short
    enough to type by hand.

    Author:  Rob MacKinnon
    Created: 2026-11-25
#>
[CmdletBinding()]
param(
    [string]$GroupTag,

    [ValidateRange(0, 120)]
    [int]$RestartDelayMinutes = 20,

    [switch]$NoRestart
)

# --- stop a click from pausing this window -------------------------------
# The hire has to click into the command window to type in it. With the
# console's QuickEdit mode on, any later click starts a text selection and
# PAUSES all output until a key is pressed. Everything after the green text
# -- including scheduling the restart -- then never happens, and the hire
# sees only a blinking cursor (PW040LXQ, 2026-12-01: paused ten minutes,
# released by Esc). Switch QuickEdit off for this window only. Best effort:
# if it fails the script carries on exactly as before. It stays off for
# this window until the window is closed; nothing is written to the
# registry, so other windows are unaffected.
if ([Environment]::OSVersion.Platform -eq 'Win32NT') {
    try {
        if (-not ('RegisterDevice.ConsoleMode' -as [type])) {
            Add-Type -Namespace RegisterDevice -Name ConsoleMode -MemberDefinition @'
[DllImport("kernel32.dll", SetLastError = true)]
public static extern IntPtr GetStdHandle(int nStdHandle);
[DllImport("kernel32.dll", SetLastError = true)]
public static extern bool GetConsoleMode(IntPtr hConsoleHandle, out uint lpMode);
[DllImport("kernel32.dll", SetLastError = true)]
public static extern bool SetConsoleMode(IntPtr hConsoleHandle, uint dwMode);
'@
        }
        $stdIn = [RegisterDevice.ConsoleMode]::GetStdHandle(-10)   # STD_INPUT_HANDLE
        $mode  = [uint32]0
        if ([RegisterDevice.ConsoleMode]::GetConsoleMode($stdIn, [ref]$mode)) {
            # Clear ENABLE_QUICK_EDIT_MODE (0x40). ENABLE_EXTENDED_FLAGS (0x80)
            # must be set or Windows ignores the QuickEdit bit.
            $newMode = ($mode -band (-bnot [uint32]0x40)) -bor [uint32]0x80
            [void][RegisterDevice.ConsoleMode]::SetConsoleMode($stdIn, $newMode)
        }
    }
    catch { }
}

Write-Host ''
Write-Host '  Registering this laptop. This takes several minutes - allow 10.' -ForegroundColor Cyan
Write-Host '  If a sign-in window appears, use your new work account.' -ForegroundColor Cyan
Write-Host '  Leave this window open until it shows green or yellow text.' -ForegroundColor Cyan
Write-Host ''

# --- preparation -----------------------------------------------------------
# Any failure here is real, so stop on it. This is also what suppresses the
# NuGet provider and untrusted-repository prompts the user would otherwise hit.
$ErrorActionPreference = 'Stop'
try {
    Set-ExecutionPolicy Bypass -Scope Process -Force
    Install-PackageProvider -Name NuGet -MinimumVersion 2.8.5.201 -Force | Out-Null
    Set-PSRepository -Name PSGallery -InstallationPolicy Trusted
    Install-Script -Name Get-WindowsAutopilotInfo -Force | Out-Null

    # Find the installed file and call it by FULL PATH, never by bare name.
    # Install-Script adds its Scripts folder to this session's PATH only the
    # first time it runs on a machine, so on any later run the bare name is
    # not found (PW040LXQ, 2026-12-01). Resolving it here, inside the try,
    # also means a missing file is reported by the block below instead of
    # as red text with nothing captured.
    $toolPath = $null
    $searchDirs = @()
    $installed = @(Get-InstalledScript -Name Get-WindowsAutopilotInfo -ErrorAction SilentlyContinue)
    if ($installed.Count -gt 0 -and $installed[0].InstalledLocation) {
        $searchDirs += $installed[0].InstalledLocation
    }
    # One fallback only: the all-users folder an elevated Install-Script
    # writes to, which is where it lands at OOBE. Deliberately NOT the
    # Documents folder -- on an IT machine that can hold a years-old copy
    # synced by OneDrive, and running a stale tool is worse than stopping.
    if ($env:ProgramFiles) {
        $searchDirs += (Join-Path $env:ProgramFiles 'WindowsPowerShell\Scripts')
    }
    foreach ($dir in $searchDirs) {
        $candidate = Join-Path $dir 'Get-WindowsAutopilotInfo.ps1'
        if (Test-Path -LiteralPath $candidate) { $toolPath = $candidate; break }
    }
    if (-not $toolPath) {
        throw 'Get-WindowsAutopilotInfo.ps1 was installed but could not be found.'
    }
}
catch {
    Write-Host ''
    Write-Host '  COULD NOT PREPARE THE LAPTOP.' -ForegroundColor Yellow
    Write-Host '  Check you are connected to Wi-Fi, then run this again.' -ForegroundColor Yellow
    Write-Host ''
    Write-Host ('  Detail: ' + $_.Exception.Message) -ForegroundColor DarkGray
    Write-Host ''
    Read-Host '  Press Enter to close'
    exit 1
}

# --- registration ----------------------------------------------------------
# MUST NOT be 'Stop'. Under Stop the cosmetic post-import NotFound described
# above becomes terminating and aborts the sync pass that follows it.
$ErrorActionPreference = 'Continue'

$callArgs = @{ Online = $true }
if ($GroupTag) { $callArgs['GroupTag'] = $GroupTag }

# *>&1 captures every stream, so none of the noise reaches the user.
#
# The one-pass do/while is NOT decoration. The WindowsAutopilotIntune
# functions fail with "Write-Error ...; break". A break with no enclosing
# loop unwinds every caller, this script included, so a failed import used
# to dump raw output and end the script before the yellow block. Inside a
# loop the break only leaves the loop. Each item is added to a list as it
# arrives so what was captured before the break (or a throw) is kept.
$captured = New-Object 'System.Collections.Generic.List[object]'
try {
    do {
        & $toolPath @callArgs *>&1 | ForEach-Object { $captured.Add($_) }
    } while ($false)
}
catch {
    $captured.Add($_)
}
$output = $captured.ToArray()

# Match the COUNT, not just the phrase. Get-WindowsAutopilotInfo prints
# "<n> devices imported successfully" on every run that reaches the end,
# so a failed import prints "0 devices imported successfully" -- which a
# bare phrase match reads as success and reports in green while throwing
# away the diagnostics. \b stops "11 devices" matching. This wrapper only
# ever registers the one machine it runs on, so 1 is the only good answer.
if ($output -match '\b1 devices imported successfully') {
    Write-Host ''
    Write-Host '  DONE. This laptop is registered.' -ForegroundColor Green
    Write-Host ''

    if ($NoRestart) {
        Write-Host '  Automatic restart is switched off (-NoRestart).' -ForegroundColor Cyan
        Write-Host '  Do not restart until the deployment profile is assigned.' -ForegroundColor Cyan
        Write-Host ''
        Read-Host '  Press Enter to close'
        exit 0
    }

    $shutdownExe  = Join-Path $env:SystemRoot 'System32\shutdown.exe'
    $totalSeconds = $RestartDelayMinutes * 60

    # Hand the restart to Windows now, so it happens even if this window is
    # closed, or frozen by a click (QuickEdit blocks console output until a
    # key is pressed). The countdown below is display only.
    # /c is meant to put our own words in the box Windows shows 10 minutes
    # before the restart ("You're about to be signed out", "Windows will
    # shut down" -- neither true at OOBE). Windows 11 build 26200 does NOT
    # show it (PW040LXQ, 2026-12-01); the green text below warns about the
    # box instead. Kept because it is harmless and is still recorded with
    # the restart in the System event log. Max 512 characters.
    $restartMessage = 'This laptop is restarting to finish setting up for Diversified. ' +
        'This is expected. Click Close. The time shown may be wrong.'
    $scheduled = $false
    try {
        & $shutdownExe /r /t $totalSeconds /c $restartMessage *> $null
        $scheduled = ($LASTEXITCODE -eq 0)
    }
    catch { $scheduled = $false }

    Write-Host "  It needs $RestartDelayMinutes minutes before it is ready to set up." -ForegroundColor Green
    if ($scheduled) {
        Write-Host '  It will RESTART ON ITS OWN when the countdown reaches zero.' -ForegroundColor Green
        Write-Host '  Leave it switched on, plugged in and on Wi-Fi.' -ForegroundColor Green
        Write-Host '  You do not need to do anything. After the restart, carry on' -ForegroundColor Green
        Write-Host '  with the email from IT.' -ForegroundColor Green
        Write-Host ''
        Write-Host '  About 10 minutes before the restart, Windows shows a box' -ForegroundColor Green
        Write-Host '  saying you are about to be signed out. That is expected.' -ForegroundColor Green
        Write-Host '  Click Close. The time in that box may be wrong.' -ForegroundColor Green
    }
    else {
        # Windows refused the schedule, so the only restart is the one this
        # script makes at zero. Closing the window would cancel it.
        Write-Host '  KEEP THIS WINDOW OPEN. This window restarts the laptop' -ForegroundColor Yellow
        Write-Host '  when the countdown reaches zero. If you close it, the' -ForegroundColor Yellow
        Write-Host '  laptop will not restart.' -ForegroundColor Yellow
        Write-Host '  Leave it switched on, plugged in and on Wi-Fi.' -ForegroundColor Green
        Write-Host '  After the restart, carry on with the email from IT.' -ForegroundColor Green
    }
    Write-Host ''

    # A stopwatch, not the clock: the clock can jump when OOBE syncs time.
    $clock = [System.Diagnostics.Stopwatch]::StartNew()
    while ($true) {
        $left = $totalSeconds - [int][math]::Floor($clock.Elapsed.TotalSeconds)
        if ($left -le 0) { break }
        $text = '  Restarting in {0:00}:{1:00}   ' -f [int][math]::Floor($left / 60), ($left % 60)
        Write-Host -NoNewline ("`r" + $text)
        Start-Sleep -Seconds 1
    }
    Write-Host ("`r" + '  Restarting now...          ')

    # If Windows refused the scheduled restart, do it directly now.
    if (-not $scheduled) {
        try { & $shutdownExe /r /t 0 *> $null } catch { }
    }

    # Still running a minute later means no restart happened. Force one,
    # and if that fails too, tell the user how to do it by hand.
    Start-Sleep -Seconds 60
    try { & $shutdownExe /r /f /t 0 *> $null } catch { }
    Start-Sleep -Seconds 30

    Write-Host ''
    Write-Host '  THE LAPTOP DID NOT RESTART ON ITS OWN.' -ForegroundColor Yellow
    Write-Host '  Hold the power button until the screen goes dark, then' -ForegroundColor Yellow
    Write-Host '  press it again to turn the laptop back on.' -ForegroundColor Yellow
    Write-Host ''
    Read-Host '  Press Enter to close'
    exit 0
}
else {
    Write-Host ''
    Write-Host '  REGISTRATION DID NOT COMPLETE.' -ForegroundColor Yellow
    Write-Host '  Photograph this screen and send it to IT:' -ForegroundColor Yellow
    Write-Host ''
    $output | Out-String | Write-Host
    Write-Host ''
}

Read-Host '  Press Enter to close'
