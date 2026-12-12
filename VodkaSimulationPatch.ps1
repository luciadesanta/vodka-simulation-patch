$nativeSource = @'
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;

public static class VodkaPatchNative
{
    public sealed class TitleModule
    {
        public long BaseAddress { get; set; }
        public uint Size { get; set; }
        public string Name { get; set; }
    }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    private struct MODULEENTRY32
    {
        public uint dwSize;
        public uint th32ModuleID;
        public uint th32ProcessID;
        public uint GlblcntUsage;
        public uint ProccntUsage;
        public IntPtr modBaseAddr;
        public uint modBaseSize;
        public IntPtr hModule;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 256)] public string szModule;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 260)] public string szExePath;
    }

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern IntPtr CreateToolhelp32Snapshot(uint flags, uint processId);

    [DllImport("kernel32.dll", EntryPoint = "Module32FirstW", CharSet = CharSet.Unicode, SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool Module32First(IntPtr snapshot, ref MODULEENTRY32 entry);

    [DllImport("kernel32.dll", EntryPoint = "Module32NextW", CharSet = CharSet.Unicode, SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool Module32Next(IntPtr snapshot, ref MODULEENTRY32 entry);

    [DllImport("kernel32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool CloseHandle(IntPtr handle);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern IntPtr OpenProcess(uint access, bool inheritHandle, uint processId);

    [DllImport("kernel32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool ReadProcessMemory(IntPtr process, IntPtr address, byte[] buffer, int size, out IntPtr bytesRead);

    [DllImport("kernel32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool WriteProcessMemory(IntPtr process, IntPtr address, byte[] buffer, int size, out IntPtr bytesWritten);

    [DllImport("kernel32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool VirtualProtectEx(IntPtr process, IntPtr address, UIntPtr size, uint newProtection, out uint oldProtection);

    public static TitleModule FindTitleModule(uint processId)
    {
        const uint SnapModule = 0x00000008;
        const uint SnapModule32 = 0x00000010;
        const uint ExpectedImageSize = 0x0B06D000;
        IntPtr snapshot = CreateToolhelp32Snapshot(SnapModule | SnapModule32, processId);
        if (snapshot == IntPtr.Zero || snapshot.ToInt64() == -1) return null;

        try
        {
            MODULEENTRY32 entry = new MODULEENTRY32();
            entry.dwSize = (uint)Marshal.SizeOf(typeof(MODULEENTRY32));
            if (!Module32First(snapshot, ref entry)) return null;

            do
            {
                string name = entry.szModule ?? String.Empty;
                string lower = name.ToLowerInvariant();
                bool knownName = lower == "game_scarlett_master.exe"
                    || (lower.StartsWith("victory-image-") && lower.EndsWith(".dll"))
                    || (lower.StartsWith("vodka-image-") && lower.EndsWith(".dll"))
                    || (lower.StartsWith("larp-image-") && lower.EndsWith(".dll"));

                if (knownName && entry.modBaseSize == ExpectedImageSize)
                {
                    return new TitleModule
                    {
                        BaseAddress = entry.modBaseAddr.ToInt64(),
                        Size = entry.modBaseSize,
                        Name = name
                    };
                }
            }
            while (Module32Next(snapshot, ref entry));

            return null;
        }
        finally
        {
            CloseHandle(snapshot);
        }
    }

    public static IntPtr OpenTarget(uint processId)
    {
        const uint VmOperation = 0x0008;
        const uint VmRead = 0x0010;
        const uint VmWrite = 0x0020;
        const uint QueryInformation = 0x0400;
        return OpenProcess(VmOperation | VmRead | VmWrite | QueryInformation, false, processId);
    }

    public static byte[] Read(IntPtr process, long address, int length)
    {
        byte[] buffer = new byte[length];
        IntPtr bytesRead;
        if (!ReadProcessMemory(process, new IntPtr(address), buffer, length, out bytesRead) || bytesRead.ToInt64() != length)
            throw new Win32Exception(Marshal.GetLastWin32Error(), "Could not read the selected process memory.");
        return buffer;
    }

    public static void Write(IntPtr process, long address, byte[] data)
    {
        IntPtr location = new IntPtr(address);
        uint oldProtection;
        if (!VirtualProtectEx(process, location, new UIntPtr((uint)data.Length), 0x40, out oldProtection))
            throw new Win32Exception(Marshal.GetLastWin32Error(), "Could not change memory protection for the selected process.");

        try
        {
            byte[] original = Read(process, address, data.Length);
            IntPtr bytesWritten;
            bool writeOk = WriteProcessMemory(process, location, data, data.Length, out bytesWritten);
            if (!writeOk || bytesWritten.ToInt64() != data.Length)
            {
                int error = Marshal.GetLastWin32Error();
                IntPtr ignoredBytes;
                WriteProcessMemory(process, location, original, original.Length, out ignoredBytes);
                throw new Win32Exception(error, "Could not write the simulation-step setting; the previous bytes were restored where possible.");
            }
        }
        finally
        {
            uint ignored;
            VirtualProtectEx(process, location, new UIntPtr((uint)data.Length), oldProtection, out ignored);
        }
    }

    public static void Close(IntPtr handle)
    {
        if (handle != IntPtr.Zero) CloseHandle(handle);
    }
}
'@
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

if ([IntPtr]::Size -ne 8) {
    [System.Windows.Forms.MessageBox]::Show('Run this helper with 64-bit Windows PowerShell.', 'VODKA Simulation Patch') | Out-Null
    exit 1
}

Add-Type -TypeDefinition $nativeSource -Language CSharp
[System.Windows.Forms.Application]::EnableVisualStyles()

$script:ImageSize = [uint32]0x0B06D000
$script:CapOffset = [long]0x06159EC0
$script:StockCap = [single]0.0666666701
$script:RateSite1 = [long]0x01E0FC62
$script:RateSite2 = [long]0x0224359A
$script:RateSite3 = [long]0x02241FDB
$script:targets = @()

$form = New-Object System.Windows.Forms.Form
$form.Text = 'VODKA Simulation Step Patch'
$form.StartPosition = 'CenterScreen'
$form.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::FixedDialog
$form.MaximizeBox = $false
$form.MinimizeBox = $true
$form.ClientSize = New-Object System.Drawing.Size(650, 360)

$title = New-Object System.Windows.Forms.Label
$title.Text = 'VODKA / LARP low-FPS slow-motion patch'
$title.Font = New-Object System.Drawing.Font('Segoe UI', 13, [System.Drawing.FontStyle]::Bold)
$title.Location = New-Object System.Drawing.Point(20, 16)
$title.Size = New-Object System.Drawing.Size(600, 28)
$form.Controls.Add($title)

$description = New-Object System.Windows.Forms.Label
$description.Text = 'Raises the title simulation-step cap in memory. It leaves the frame-rate setting unchanged.'
$description.Location = New-Object System.Drawing.Point(22, 52)
$description.Size = New-Object System.Drawing.Size(600, 24)
$form.Controls.Add($description)

$processLabel = New-Object System.Windows.Forms.Label
$processLabel.Text = 'Detected game process:'
$processLabel.Location = New-Object System.Drawing.Point(22, 95)
$processLabel.Size = New-Object System.Drawing.Size(150, 22)
$form.Controls.Add($processLabel)

$processBox = New-Object System.Windows.Forms.ComboBox
$processBox.Location = New-Object System.Drawing.Point(176, 91)
$processBox.Size = New-Object System.Drawing.Size(355, 26)
$processBox.DropDownStyle = [System.Windows.Forms.ComboBoxStyle]::DropDownList
$form.Controls.Add($processBox)

$refreshButton = New-Object System.Windows.Forms.Button
$refreshButton.Text = 'Refresh'
$refreshButton.Location = New-Object System.Drawing.Point(542, 90)
$refreshButton.Size = New-Object System.Drawing.Size(86, 28)
$form.Controls.Add($refreshButton)

$capLabel = New-Object System.Windows.Forms.Label
$capLabel.Text = 'Maximum simulation step (ms):'
$capLabel.Location = New-Object System.Drawing.Point(22, 143)
$capLabel.Size = New-Object System.Drawing.Size(220, 22)
$form.Controls.Add($capLabel)

$capInput = New-Object System.Windows.Forms.NumericUpDown
$capInput.Minimum = [decimal]70
$capInput.Maximum = [decimal]250
$capInput.Increment = [decimal]10
$capInput.Value = [decimal]150
$capInput.Location = New-Object System.Drawing.Point(245, 140)
$capInput.Size = New-Object System.Drawing.Size(90, 26)
$form.Controls.Add($capInput)

$stockHint = New-Object System.Windows.Forms.Label
$stockHint.Text = 'Default 150 ms; stock is 66.67 ms.'
$stockHint.Location = New-Object System.Drawing.Point(350, 143)
$stockHint.Size = New-Object System.Drawing.Size(278, 22)
$form.Controls.Add($stockHint)

$applyButton = New-Object System.Windows.Forms.Button
$applyButton.Text = 'Apply simulation patch'
$applyButton.Location = New-Object System.Drawing.Point(22, 190)
$applyButton.Size = New-Object System.Drawing.Size(190, 38)
$form.Controls.Add($applyButton)

$restoreButton = New-Object System.Windows.Forms.Button
$restoreButton.Text = 'Restore stock value'
$restoreButton.Location = New-Object System.Drawing.Point(224, 190)
$restoreButton.Size = New-Object System.Drawing.Size(170, 38)
$form.Controls.Add($restoreButton)

$statusButton = New-Object System.Windows.Forms.Button
$statusButton.Text = 'Read status'
$statusButton.Location = New-Object System.Drawing.Point(406, 190)
$statusButton.Size = New-Object System.Drawing.Size(130, 38)
$form.Controls.Add($statusButton)

$statusLabel = New-Object System.Windows.Forms.Label
$statusLabel.Text = 'Start VODKA and enter the game, then select Refresh.'
$statusLabel.Location = New-Object System.Drawing.Point(22, 250)
$statusLabel.Size = New-Object System.Drawing.Size(606, 52)
$statusLabel.BorderStyle = [System.Windows.Forms.BorderStyle]::FixedSingle
$statusLabel.Padding = New-Object System.Windows.Forms.Padding(7)
$form.Controls.Add($statusLabel)

$footer = New-Object System.Windows.Forms.Label
$footer.Text = 'RAM only · GTA VI Xbox Series build 1.0.2.1 · Close the game to discard the patch.'
$footer.Location = New-Object System.Drawing.Point(22, 320)
$footer.Size = New-Object System.Drawing.Size(606, 22)
$form.Controls.Add($footer)

function Get-SelectedTarget {
    $index = $processBox.SelectedIndex
    if ($index -lt 0 -or $index -ge $script:targets.Count) { return $null }
    return $script:targets[$index]
}

function Update-TargetList {
    $keepPid = $null
    $current = Get-SelectedTarget
    if ($null -ne $current) { $keepPid = $current.Pid }

    $found = New-Object 'System.Collections.Generic.List[object]'
    foreach ($p in [System.Diagnostics.Process]::GetProcesses()) {
        try {
            $module = [VodkaPatchNative]::FindTitleModule([uint32]$p.Id)
            if ($null -ne $module) {
                $found.Add([pscustomobject]@{
                    Pid = [int]$p.Id
                    ProcessName = [string]$p.ProcessName
                    ModuleName = [string]$module.Name
                    BaseAddress = [long]$module.BaseAddress
                    Display = ('{0}.exe  |  PID {1}  |  {2}' -f $p.ProcessName, $p.Id, $module.Name)
                })
            }
        }
        catch {
            # Processes that cannot be inspected are omitted from the list.
        }
        finally {
            $p.Dispose()
        }
    }

    $script:targets = @($found | Sort-Object @{ Expression = { if ($_.ProcessName -ieq 'vodka') { 0 } elseif ($_.ProcessName -ieq 'larp') { 1 } else { 2 } } }, ProcessName, Pid)
    $processBox.Items.Clear()
    foreach ($target in $script:targets) { [void]$processBox.Items.Add($target.Display) }

    if ($script:targets.Count -eq 0) {
        $statusLabel.Text = 'No compatible game image found. Start the VODKA game, then refresh after entering the title.'
        return
    }

    $chosen = 0
    if ($null -ne $keepPid) {
        for ($i = 0; $i -lt $script:targets.Count; $i++) {
            if ($script:targets[$i].Pid -eq $keepPid) { $chosen = $i; break }
        }
    }
    $processBox.SelectedIndex = $chosen
    $statusLabel.Text = 'Select the game process. Use Apply to remove low-FPS slow motion; Read status changes nothing.'
}

function Test-RateSite1([byte[]]$bytes) {
    if ($bytes.Length -lt 6) { return $false }
    if ($bytes[0] -eq 0x8B -and $bytes[1] -eq 0x87 -and $bytes[2] -eq 0x10 -and $bytes[3] -eq 0x02 -and $bytes[4] -eq 0x00 -and $bytes[5] -eq 0x00) { return $true }
    if ($bytes[0] -eq 0xB8 -and $bytes[5] -eq 0x90) {
        $rate = [BitConverter]::ToUInt32($bytes, 1)
        return ($rate -ge 1 -and $rate -le 240)
    }
    return $false
}

function Test-RateSite2([byte[]]$bytes) {
    if ($bytes.Length -lt 6) { return $false }
    if ($bytes[0] -eq 0x8B -and $bytes[1] -eq 0x86 -and $bytes[2] -eq 0x10 -and $bytes[3] -eq 0x02 -and $bytes[4] -eq 0x00 -and $bytes[5] -eq 0x00) { return $true }
    if ($bytes[0] -eq 0xB8 -and $bytes[5] -eq 0x90) {
        $rate = [BitConverter]::ToUInt32($bytes, 1)
        return ($rate -ge 1 -and $rate -le 240)
    }
    return $false
}

function Test-RateSite3([byte[]]$bytes) {
    if ($bytes.Length -lt 7) { return $false }
    if ($bytes[0] -eq 0x83 -and $bytes[1] -eq 0xB8 -and $bytes[2] -eq 0x10 -and $bytes[3] -eq 0x02 -and $bytes[4] -eq 0x00 -and $bytes[5] -eq 0x00) { return $true }
    if ($bytes[0] -eq 0xB8 -and $bytes[5] -eq 0xEB -and $bytes[6] -eq 0x0D) {
        $rate = [BitConverter]::ToUInt32($bytes, 1)
        return ($rate -ge 1 -and $rate -le 240)
    }
    return $false
}

function Invoke-CapAction([string]$action) {
    $target = Get-SelectedTarget
    if ($null -eq $target) {
        $statusLabel.Text = 'Select a detected VODKA/LARP game process first.'
        return
    }

    $handle = [VodkaPatchNative]::OpenTarget([uint32]$target.Pid)
    if ($handle -eq [IntPtr]::Zero) {
        $statusLabel.Text = 'Could not open the selected process. Run this helper at the same permission level as VODKA.'
        return
    }

    try {
        $base = [long]$target.BaseAddress
        $capBytes = [VodkaPatchNative]::Read($handle, $base + $script:CapOffset, 4)
        $currentCap = [BitConverter]::ToSingle($capBytes, 0)
        $site1 = [VodkaPatchNative]::Read($handle, $base + $script:RateSite1, 6)
        $site2 = [VodkaPatchNative]::Read($handle, $base + $script:RateSite2, 6)
        $site3 = [VodkaPatchNative]::Read($handle, $base + $script:RateSite3, 7)

        if (-not (Test-RateSite1 $site1) -or -not (Test-RateSite2 $site2) -or -not (Test-RateSite3 $site3)) {
            throw 'The game timing signatures do not match the supported GTA VI 1.0.2.1 image. No memory was changed.'
        }
        if ([single]::IsNaN($currentCap) -or [single]::IsInfinity($currentCap) -or $currentCap -lt 0.03 -or $currentCap -gt 1.0) {
            throw 'The simulation-cap value is outside the expected range. No memory was changed.'
        }

        if ($action -eq 'status') {
            $statusLabel.Text = ('Compatible image detected in {0} (PID {1}). Current simulation-step cap: {2} ms. No values changed.' -f $target.ProcessName, $target.Pid, [Math]::Round($currentCap * 1000.0, 2))
            return
        }
        elseif ($action -eq 'apply') {
            $capMs = [double]$capInput.Value
            $newCap = [single]($capMs / 1000.0)
        }
        elseif ($action -eq 'restore') {
            $capMs = 66.66667
            $newCap = $script:StockCap
        }
        else {
            throw 'Unknown action requested.'
        }

        [VodkaPatchNative]::Write($handle, $base + $script:CapOffset, [BitConverter]::GetBytes([single]$newCap))
        $verify = [BitConverter]::ToSingle([VodkaPatchNative]::Read($handle, $base + $script:CapOffset, 4), 0)
        if ([Math]::Abs(($verify - $newCap) * 1000.0) -gt 0.05) {
            try { [VodkaPatchNative]::Write($handle, $base + $script:CapOffset, $capBytes) } catch { }
            throw 'The value did not read back correctly; the previous value was restored.'
        }

        if ($action -eq 'apply') {
            $statusLabel.Text = ('Applied {0} ms simulation-step cap to {1} (PID {2}). Frame-rate setting was left alone.' -f $capMs, $target.ProcessName, $target.Pid)
        }
        else {
            $statusLabel.Text = ('Restored stock 66.67 ms simulation-step cap for {0} (PID {1}).' -f $target.ProcessName, $target.Pid)
        }
    }
    catch {
        $statusLabel.Text = $_.Exception.Message
        [System.Windows.Forms.MessageBox]::Show($_.Exception.Message, 'VODKA Simulation Patch', [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Warning) | Out-Null
    }
    finally {
        [VodkaPatchNative]::Close($handle)
    }
}

$refreshButton.Add_Click({ Update-TargetList })
$applyButton.Add_Click({ Invoke-CapAction 'apply' })
$restoreButton.Add_Click({ Invoke-CapAction 'restore' })
$statusButton.Add_Click({ Invoke-CapAction 'status' })

$form.Add_Shown({ Update-TargetList })
[void]$form.ShowDialog()