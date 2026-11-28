#Requires -Version 5.1
<#
    PloyeX (PYX) - Windows Performance Tweak Tool  (v2.2)
    Author: mmiittrr00
    Calistirma:  irm "https://raw.githubusercontent.com/mitr0-ops/PloyeX/main/PYX.ps1" | iex
#>

# ====== AYAR: scriptini yukledigin linki buraya yaz ======
$PYX_URL = "https://raw.githubusercontent.com/mitr0-ops/PloyeX/main/PYX.ps1"
# =========================================================

# ====== AYAR: Firebase Web API anahtari (tum PC'lerde ayni hesap icin) ======
# Bos birakilirsa hesap sadece olusturuldugu bilgisayarda calisir
$FIREBASE_KEY = "AIzaSyC_sJqHW3BK3PWnAieV-krv8CYAzqSC_fc"
# ============================================================================

# mmiittrr00 - imza (kodun sahibi)
$__w = ('mm', 'ii', 'tt', 'rr', '00') -join ''

# ---------- Yonetici kontrolu ----------
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
           ).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    if ($PSCommandPath) {
        Start-Process powershell -Verb RunAs -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`""
    } else {
        Start-Process powershell -Verb RunAs -ArgumentList "-NoProfile -ExecutionPolicy Bypass -Command `"irm '$PYX_URL' | iex`""
    }
    exit
}

$Host.UI.RawUI.WindowTitle = "PloyeX"

# Konsol penceresini gizlemek/gostermek icin
try {
    Add-Type -Name Win -Namespace PYXNative -MemberDefinition @'
[DllImport("kernel32.dll")] public static extern IntPtr GetConsoleWindow();
[DllImport("user32.dll")]   public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
'@
} catch { }
function Show-Console($show) {
    try { [void][PYXNative.Win]::ShowWindow([PYXNative.Win]::GetConsoleWindow(), $(if ($show) { 5 } else { 0 })) } catch { }
}

trap {
    Show-Console $true
    Write-Host ""
    Write-Host "[PYX HATA] $($_.Exception.Message)" -ForegroundColor Red
    Write-Host $_.InvocationInfo.PositionMessage -ForegroundColor DarkGray
    Read-Host "Kapatmak icin Enter'a bas"
    exit
}

Clear-Host
Write-Host @"

  ____  __   __ __  __
 |  _ \ \ \ / / \ \/ /
 | |_) | \ V /   \  /
 |  __/   | |    /  \
 |_|      |_|   /_/\_\

        P l o y e X   -   Performance Toolkit

"@ -ForegroundColor Cyan

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

# ---------- Yardimci fonksiyonlar ----------
function Set-Reg {
    param($Path, $Name, $Value, $Type = "DWord")
    if (-not (Test-Path $Path)) { New-Item -Path $Path -Force | Out-Null }
    New-ItemProperty -Path $Path -Name $Name -Value $Value -PropertyType $Type -Force | Out-Null
}
function Remove-Reg {
    param($Path, $Name)
    Remove-ItemProperty -Path $Path -Name $Name -ErrorAction SilentlyContinue
}

# Windows'un reklam / oneri sistemi (ContentDeliveryManager)
$CDM = "HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager"
function Set-CDM {
    param([string[]]$Names, [int]$Value)
    foreach ($n in $Names) { Set-Reg $CDM $n $Value }
}
$ExplorerAdv = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced"

# ---------- NVIDIA surucu ayarlari (resmi NVAPI, nvapi64.dll) ----------
$NvSource = @'
using System;
using System.Runtime.InteropServices;
public static class PyxNv {
    [DllImport("nvapi64.dll", EntryPoint = "nvapi_QueryInterface", CallingConvention = CallingConvention.Cdecl)]
    static extern IntPtr Query(uint id);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate int D0();
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate int DOut(out IntPtr h);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate int DH(IntPtr h);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate int DProf(IntPtr h, out IntPtr p);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate int DSet(IntPtr h, IntPtr p, IntPtr s);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate int DRestore(IntPtr h, IntPtr p, uint id);
    static T F<T>(uint id) {
        IntPtr p = Query(id);
        if (p == IntPtr.Zero) throw new Exception("NVAPI fonksiyonu bulunamadi: " + id.ToString("X8"));
        return (T)(object)Marshal.GetDelegateForFunctionPointer(p, typeof(T));
    }
    static void Check(int r, string what) { if (r != 0) throw new Exception(what + " basarisiz (NVAPI kodu " + r + ")"); }

    // NVDRS_SETTING v1: 12320 bayt; settingId=4100, deger=8220
    const int Size = 12320;
    public static string Run(uint[] ids, uint[] values, bool restore) {
        Check(F<D0>(0x0150E828)(), "NVAPI baslatma");
        IntPtr s; Check(F<DOut>(0x0694D52E)(out s), "Oturum");
        string failed = "";
        try {
            Check(F<DH>(0x375DBD6B)(s), "Ayarlari okuma");
            IntPtr prof; Check(F<DProf>(0xDA8466A0)(s, out prof), "Genel profil");
            for (int i = 0; i < ids.Length; i++) {
                int r;
                if (restore) {
                    r = F<DRestore>(0x53F0381E)(s, prof, ids[i]);
                    if (r == -160) r = 0;   // ayar zaten varsayilanda
                } else {
                    IntPtr mem = Marshal.AllocHGlobal(Size);
                    try {
                        for (int o = 0; o < Size; o += 4) Marshal.WriteInt32(mem, o, 0);
                        Marshal.WriteInt32(mem, 0, Size | (1 << 16));
                        Marshal.WriteInt32(mem, 4100, unchecked((int)ids[i]));
                        Marshal.WriteInt32(mem, 8220, unchecked((int)values[i]));
                        r = F<DSet>(0x577DD202)(s, prof, mem);
                    } finally { Marshal.FreeHGlobal(mem); }
                }
                if (r != 0) failed += "0x" + ids[i].ToString("X8") + " (kod " + r + ") ";
            }
            Check(F<DH>(0xFCBC7E14)(s), "Kaydetme");
        } finally { F<DH>(0xDAD9CFF8)(s); }
        return failed;
    }
}
'@
function Set-NvidiaProfile([bool]$restore) {
    if (-not (Test-Path "$env:WINDIR\System32\nvapi64.dll")) { throw "NVIDIA surucusu bulunamadi." }
    if (-not ('PyxNv' -as [type])) { Add-Type -TypeDefinition $NvSource }
    # Sira: guc modu, doku kalitesi, v-sync, shader onbellegi (10 GB), dusuk gecikme (3 ayar)
    $ids    = [uint32[]](0x1057EB71, 0x00CE2691, 0x00A879CF, 0x00AC8497, 0x007BA09E, 0x0005F543, 0x10835000)
    $values = [uint32[]](1,          20,         0x08416747, 10240,      1,          1,          0)
    $failed = [PyxNv]::Run($ids, $values, $restore)
    if ($failed) { throw "Bazi ayarlar yazilamadi: $failed" }
}

# ---------- Tweak listesi ----------
# Rec = $true ise "Onerilenleri Sec" ile isaretlenir
# Cat = kategori basligi (ayni kategoriler art arda durmali)
# Ex  = $true ise islemden sonra Explorer yeniden baslatilir
$Tweaks = @(

# ===== BASLANGIC =====
@{ Name="Geri Yukleme Noktasi Olustur"; Rec=$true; Cat="Baslangic"
   Desc="Herhangi bir sorunda sistemi eski haline dondurebilmen icin."
   Apply={
       Set-Reg "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore" "SystemRestorePointCreationFrequency" 0
       Enable-ComputerRestore -Drive "$env:SystemDrive\" -ErrorAction SilentlyContinue
       Checkpoint-Computer -Description "PloyeX" -RestorePointType MODIFY_SETTINGS
   }
   Undo={ }
},

# ===== PERFORMANS =====
@{ Name="Ultimate Performance Guc Plani"; Rec=$true; Cat="Performans"
   Desc="Islemciyi uyku/dusuk frekans modlarina sokmayan maksimum performans plani."
   Apply={
       $out = powercfg -duplicatescheme e9a42b02-d5df-448d-aa00-03f14749eb61 2>&1
       if ("$out" -match '([0-9a-fA-F\-]{36})') { powercfg -setactive $Matches[1] }
       else { throw "Plan olusturulamadi" }
   }
   Undo={ powercfg -setactive 381b4222-f694-41f0-9685-ff5bb260df2e }
},

@{ Name="On Plan Uygulama Onceligi"; Rec=$true; Cat="Performans"
   Desc="Oynadigin oyun/uygulama arka plan islerinden daha fazla islemci zamani alir."
   Apply={ Set-Reg "HKLM:\SYSTEM\CurrentControlSet\Control\PriorityControl" "Win32PrioritySeparation" 38 }
   Undo={ Set-Reg "HKLM:\SYSTEM\CurrentControlSet\Control\PriorityControl" "Win32PrioritySeparation" 2 }
},

@{ Name="Power Throttling'i Kapat"; Rec=$true; Cat="Performans"
   Desc="Windows'un islemci hizini arka planda kisitlamasini engeller."
   Apply={ Set-Reg "HKLM:\SYSTEM\CurrentControlSet\Control\Power\PowerThrottling" "PowerThrottlingOff" 1 }
   Undo={ Remove-Reg "HKLM:\SYSTEM\CurrentControlSet\Control\Power\PowerThrottling" "PowerThrottlingOff" }
},

@{ Name="Baslangic Gecikmesini Kapat"; Rec=$true; Cat="Performans"
   Desc="Windows acilisinda baslangic programlarinin bekletilmesini kaldirir, masaustu daha hizli hazir olur."
   Apply={ Set-Reg "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Serialize" "StartupDelayInMSec" 0 }
   Undo={ Remove-Reg "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Serialize" "StartupDelayInMSec" }
},

@{ Name="Hizli Baslat'i Kapat"; Rec=$false; Cat="Performans"
   Desc="Kapat/Ac dongusunun gercekten temiz yapilmasini saglar. Acilis biraz yavaslayabilir."
   Apply={ Set-Reg "HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Power" "HiberbootEnabled" 0 }
   Undo={ Set-Reg "HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Power" "HiberbootEnabled" 1 }
},

# ===== OYUN =====
@{ Name="Game Mode'u Ac"; Rec=$true; Cat="Oyun"
   Desc="Windows'un oyun sirasinda arka plan islerini kisitlamasini saglar."
   Apply={
       Set-Reg "HKCU:\Software\Microsoft\GameBar" "AutoGameModeEnabled" 1
       Set-Reg "HKCU:\Software\Microsoft\GameBar" "AllowAutoGameMode" 1
   }
   Undo={ Set-Reg "HKCU:\Software\Microsoft\GameBar" "AutoGameModeEnabled" 0 }
},

@{ Name="Game DVR / Arka Plan Kaydini Kapat"; Rec=$true; Cat="Oyun"
   Desc="Gizli oyun kaydi ozelligi FPS dusurur. Kapatinca CPU/GPU yuku azalir."
   Apply={
       Set-Reg "HKCU:\System\GameConfigStore" "GameDVR_Enabled" 0
       Set-Reg "HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR" "AppCaptureEnabled" 0
       Set-Reg "HKLM:\SOFTWARE\Policies\Microsoft\Windows\GameDVR" "AllowGameDVR" 0
   }
   Undo={
       Set-Reg "HKCU:\System\GameConfigStore" "GameDVR_Enabled" 1
       Set-Reg "HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR" "AppCaptureEnabled" 1
       Remove-Reg "HKLM:\SOFTWARE\Policies\Microsoft\Windows\GameDVR" "AllowGameDVR"
   }
},

@{ Name="Hardware GPU Scheduling (HAGS)"; Rec=$true; Cat="Oyun"
   Desc="GPU kendi bellegini yonetir, gecikmeyi azaltir. (Yeni nesil ekran kartlari, yeniden baslatma ister)"
   Apply={ Set-Reg "HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers" "HwSchMode" 2 }
   Undo={ Remove-Reg "HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers" "HwSchMode" }
},

@{ Name="Oyun Oncelik Ayarlari (MMCSS)"; Rec=$true; Cat="Oyun"
   Desc="Oyunlara daha yuksek CPU/GPU onceligi verir, ag kisitlamasini kaldirir."
   Apply={
       $p = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile"
       Set-Reg $p "NetworkThrottlingIndex" -1
       Set-Reg $p "SystemResponsiveness" 0
       $g = "$p\Tasks\Games"
       Set-Reg $g "GPU Priority" 8
       Set-Reg $g "Priority" 6
       Set-Reg $g "Scheduling Category" "High" "String"
       Set-Reg $g "SFIO Priority" "High" "String"
   }
   Undo={
       $p = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile"
       Set-Reg $p "NetworkThrottlingIndex" 10
       Set-Reg $p "SystemResponsiveness" 20
       $g = "$p\Tasks\Games"
       Set-Reg $g "GPU Priority" 8
       Set-Reg $g "Priority" 2
       Set-Reg $g "Scheduling Category" "Medium" "String"
       Set-Reg $g "SFIO Priority" "Normal" "String"
   }
},

@{ Name="Fare Hizlandirmasini Kapat"; Rec=$true; Cat="Oyun"
   Desc="Nisan almada 1:1 fare hareketi (FPS oyunlari icin onemli)."
   Apply={
       Set-Reg "HKCU:\Control Panel\Mouse" "MouseSpeed" "0" "String"
       Set-Reg "HKCU:\Control Panel\Mouse" "MouseThreshold1" "0" "String"
       Set-Reg "HKCU:\Control Panel\Mouse" "MouseThreshold2" "0" "String"
   }
   Undo={
       Set-Reg "HKCU:\Control Panel\Mouse" "MouseSpeed" "1" "String"
       Set-Reg "HKCU:\Control Panel\Mouse" "MouseThreshold1" "6" "String"
       Set-Reg "HKCU:\Control Panel\Mouse" "MouseThreshold2" "10" "String"
   }
},

@{ Name="Yapiskan Tuslari (Sticky Keys) Kapat"; Rec=$true; Cat="Oyun"
   Desc="Shift'e 5 kere basinca oyunun ortasinda cikan can sikici pencereyi engeller."
   Apply={ Set-Reg "HKCU:\Control Panel\Accessibility\StickyKeys" "Flags" "58" "String" }
   Undo={ Set-Reg "HKCU:\Control Panel\Accessibility\StickyKeys" "Flags" "510" "String" }
},

# ===== AG =====
@{ Name="Ping Dusurme (Nagle Kapat)"; Rec=$true; Cat="Ag"
   Desc="Online oyunlarda paket gecikmesini azaltir."
   Apply={
       Get-ChildItem "HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces" | ForEach-Object {
           Set-Reg $_.PSPath "TcpAckFrequency" 1
           Set-Reg $_.PSPath "TCPNoDelay" 1
       }
   }
   Undo={
       Get-ChildItem "HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces" | ForEach-Object {
           Remove-Reg $_.PSPath "TcpAckFrequency"
           Remove-Reg $_.PSPath "TCPNoDelay"
       }
   }
},

@{ Name="Delivery Optimization Kapat"; Rec=$true; Cat="Ag"
   Desc="Windows'un internetini baska bilgisayarlara guncelleme dagitmak icin kullanmasini durdurur."
   Apply={
       Set-Reg "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\DeliveryOptimization\Config" "DODownloadMode" 0
       Set-Reg "HKLM:\SOFTWARE\Policies\Microsoft\Windows\DeliveryOptimization" "DODownloadMode" 0
   }
   Undo={
       Remove-Reg "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\DeliveryOptimization\Config" "DODownloadMode"
       Remove-Reg "HKLM:\SOFTWARE\Policies\Microsoft\Windows\DeliveryOptimization" "DODownloadMode"
   }
},

# ===== REKLAMLAR VE ONERILER =====
@{ Name="Dosya Gezgini Reklamlarini Kapat"; Rec=$true; Cat="Reklamlar ve Oneriler"
   Desc="Dosya Gezgini'nde cikan OneDrive / Microsoft 365 tanitim bildirimlerini gizler."
   Apply={ Set-Reg $ExplorerAdv "ShowSyncProviderNotifications" 0 }
   Undo={ Set-Reg $ExplorerAdv "ShowSyncProviderNotifications" 1 }
},

@{ Name="Kilit Ekrani Ipuclari ve Reklamlarini Kapat"; Rec=$true; Cat="Reklamlar ve Oneriler"
   Desc="Kilit ekranindaki 'eglenceli bilgiler', ipuclari ve reklam yerlesimlerini kapatir."
   Apply={ Set-CDM @("RotatingLockScreenEnabled","RotatingLockScreenOverlayEnabled","SubscribedContent-338387Enabled") 0 }
   Undo={ Set-CDM @("RotatingLockScreenEnabled","RotatingLockScreenOverlayEnabled","SubscribedContent-338387Enabled") 1 }
},

@{ Name="Ayarlar Uygulamasi Reklamlarini Kapat"; Rec=$true; Cat="Reklamlar ve Oneriler"
   Desc="Ayarlar icinde gorunen onerilen icerik ve tanitimlari gizler."
   Apply={ Set-CDM @("SubscribedContent-338393Enabled","SubscribedContent-353694Enabled","SubscribedContent-353696Enabled") 0 }
   Undo={ Set-CDM @("SubscribedContent-338393Enabled","SubscribedContent-353694Enabled","SubscribedContent-353696Enabled") 1 }
},

@{ Name="Genel Ipuclari ve Reklamlari Kapat"; Rec=$true; Cat="Reklamlar ve Oneriler"
   Desc="Windows'un 'ipucu, puf noktasi ve oneri' gosterme ozelligini kapatir."
   Apply={ Set-CDM @("SubscribedContent-338389Enabled","SoftLandingEnabled") 0 }
   Undo={ Set-CDM @("SubscribedContent-338389Enabled","SoftLandingEnabled") 1 }
},

@{ Name="'Kurulumu Bitir' Reklamlarini Kapat"; Rec=$true; Cat="Reklamlar ve Oneriler"
   Desc="Bilgisayari kurmayi bitirmeye yonelik surekli cikan 'Finish Setup' ekranini kapatir."
   Apply={ Set-Reg "HKCU:\Software\Microsoft\Windows\CurrentVersion\UserProfileEngagement" "ScoobeSystemSettingEnabled" 0 }
   Undo={ Set-Reg "HKCU:\Software\Microsoft\Windows\CurrentVersion\UserProfileEngagement" "ScoobeSystemSettingEnabled" 1 }
},

@{ Name="'Hos Geldiniz Deneyimi' Reklamlarini Kapat"; Rec=$true; Cat="Reklamlar ve Oneriler"
   Desc="Guncellemelerden sonra cikan 'Windows'a hos geldiniz' tanitim sayfasini kapatir."
   Apply={ Set-CDM @("SubscribedContent-310093Enabled") 0 }
   Undo={ Set-CDM @("SubscribedContent-310093Enabled") 1 }
},

@{ Name="Kisisellestirilmis Reklamlari Kapat"; Rec=$true; Cat="Reklamlar ve Oneriler"
   Desc="Reklam kimligini kapatir, uygulamalarin seni reklam icin takip etmesini engeller."
   Apply={
       Set-Reg "HKCU:\Software\Microsoft\Windows\CurrentVersion\AdvertisingInfo" "Enabled" 0
       Set-Reg "HKCU:\Control Panel\International\User Profile" "HttpAcceptLanguageOptOut" 1
   }
   Undo={
       Set-Reg "HKCU:\Software\Microsoft\Windows\CurrentVersion\AdvertisingInfo" "Enabled" 1
       Remove-Reg "HKCU:\Control Panel\International\User Profile" "HttpAcceptLanguageOptOut"
   }
},

@{ Name="'Ozellestirilmis Deneyimler'i Kapat"; Rec=$true; Cat="Reklamlar ve Oneriler"
   Desc="Tanilama verilerinin kisisel oneriler ve reklamlar icin kullanilmasini engeller."
   Apply={ Set-Reg "HKCU:\Software\Microsoft\Windows\CurrentVersion\Privacy" "TailoredExperiencesWithDiagnosticDataEnabled" 0 }
   Undo={ Set-Reg "HKCU:\Software\Microsoft\Windows\CurrentVersion\Privacy" "TailoredExperiencesWithDiagnosticDataEnabled" 1 }
},

@{ Name="Baslat Menusu Reklamlarini Kapat"; Rec=$true; Cat="Reklamlar ve Oneriler"
   Desc="Baslat menusundeki onerilen uygulamalari ve otomatik yuklenen sponsorlu uygulamalari engeller."
   Apply={
       Set-CDM @("SubscribedContent-338388Enabled","SystemPaneSuggestionsEnabled","SilentInstalledAppsEnabled","PreInstalledAppsEnabled","PreInstalledAppsEverEnabled","OemPreInstalledAppsEnabled","ContentDeliveryAllowed") 0
       Set-Reg $ExplorerAdv "Start_IrisRecommendations" 0
   }
   Undo={
       Set-CDM @("SubscribedContent-338388Enabled","SystemPaneSuggestionsEnabled","SilentInstalledAppsEnabled","PreInstalledAppsEnabled","PreInstalledAppsEverEnabled","OemPreInstalledAppsEnabled","ContentDeliveryAllowed") 1
       Set-Reg $ExplorerAdv "Start_IrisRecommendations" 1
   }
},

@{ Name="'Bildirim Onerileri'ni Kapat"; Rec=$true; Cat="Reklamlar ve Oneriler"
   Desc="Windows'un bildirim olarak gonderdigi 'onerilen' tanitimlari kapatir."
   Apply={ Set-Reg "HKCU:\Software\Microsoft\Windows\CurrentVersion\Notifications\Settings\Windows.SystemToast.Suggested" "Enabled" 0 }
   Undo={ Set-Reg "HKCU:\Software\Microsoft\Windows\CurrentVersion\Notifications\Settings\Windows.SystemToast.Suggested" "Enabled" 1 }
},

# ===== ARAMA VE EDGE =====
@{ Name="Aramada Bing Sonuclarini Kapat"; Rec=$true; Cat="Arama ve Edge"
   Desc="Baslat menusunde arama yaparken internet (Bing) sonuclarinin cikmasini engeller."
   Apply={
       Set-Reg "HKCU:\Software\Microsoft\Windows\CurrentVersion\Search" "BingSearchEnabled" 0
       Set-Reg "HKCU:\Software\Policies\Microsoft\Windows\Explorer" "DisableSearchBoxSuggestions" 1
       Set-Reg "HKLM:\SOFTWARE\Policies\Microsoft\Windows\Explorer" "DisableSearchBoxSuggestions" 1
   }
   Undo={
       Set-Reg "HKCU:\Software\Microsoft\Windows\CurrentVersion\Search" "BingSearchEnabled" 1
       Remove-Reg "HKCU:\Software\Policies\Microsoft\Windows\Explorer" "DisableSearchBoxSuggestions"
       Remove-Reg "HKLM:\SOFTWARE\Policies\Microsoft\Windows\Explorer" "DisableSearchBoxSuggestions"
   }
},

@{ Name="Edge Arama Cubugu Widget'ini Kapat"; Rec=$true; Cat="Arama ve Edge"
   Desc="Edge'in masaustunde gosterdigi arama cubugu widget'ini kapatir."
   Apply={ Set-Reg "HKLM:\SOFTWARE\Policies\Microsoft\Edge" "WebWidgetAllowed" 0 }
   Undo={ Remove-Reg "HKLM:\SOFTWARE\Policies\Microsoft\Edge" "WebWidgetAllowed" }
},

@{ Name="Edge Reklam ve Onerilerini Kapat"; Rec=$false; Cat="Arama ve Edge"
   Desc="Edge'de onerilen icerik, ilk calistirma ekrani, alisveris asistani ve kisisellestirilmis raporlamayi kapatir."
   Apply={
       $e = "HKLM:\SOFTWARE\Policies\Microsoft\Edge"
       Set-Reg $e "ShowRecommendationsEnabled" 0
       Set-Reg $e "HideFirstRunExperience" 1
       Set-Reg $e "PersonalizationReportingEnabled" 0
       Set-Reg $e "EdgeShoppingAssistantEnabled" 0
   }
   Undo={
       $e = "HKLM:\SOFTWARE\Policies\Microsoft\Edge"
       Remove-Reg $e "ShowRecommendationsEnabled"
       Remove-Reg $e "HideFirstRunExperience"
       Remove-Reg $e "PersonalizationReportingEnabled"
       Remove-Reg $e "EdgeShoppingAssistantEnabled"
   }
},

# ===== GIZLILIK =====
@{ Name="Arka Plan Uygulamalarini Kapat"; Rec=$true; Cat="Gizlilik"
   Desc="Kullanmadigin Store uygulamalarinin arkada RAM/CPU yemesini engeller."
   Apply={ Set-Reg "HKCU:\Software\Microsoft\Windows\CurrentVersion\BackgroundAccessApplications" "GlobalUserDisabled" 1 }
   Undo={ Set-Reg "HKCU:\Software\Microsoft\Windows\CurrentVersion\BackgroundAccessApplications" "GlobalUserDisabled" 0 }
},

@{ Name="Telemetri / Veri Toplamayi Kapat"; Rec=$true; Cat="Gizlilik"
   Desc="DiagTrack servisini ve telemetriyi kapatir, arka plan yukunu azaltir."
   Apply={
       Set-Reg "HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection" "AllowTelemetry" 0
       Stop-Service DiagTrack -Force -ErrorAction SilentlyContinue
       Set-Service DiagTrack -StartupType Disabled
   }
   Undo={
       Remove-Reg "HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection" "AllowTelemetry"
       Set-Service DiagTrack -StartupType Automatic
       Start-Service DiagTrack -ErrorAction SilentlyContinue
   }
},

@{ Name="Konum Servislerini Kapat"; Rec=$false; Cat="Gizlilik"
   Desc="Uygulamalarin konumuna erismesini sistem genelinde engeller."
   Apply={ Set-Reg "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\location" "Value" "Deny" "String" }
   Undo={ Set-Reg "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\location" "Value" "Allow" "String" }
},

@{ Name="Windows Spotlight Ozelliklerini Kapat"; Rec=$false; Cat="Gizlilik"
   Desc="Windows Spotlight'in masaustu ve kilit ekraninda resim/oneri gostermesini kapatir."
   Apply={
       $c = "HKCU:\Software\Policies\Microsoft\Windows\CloudContent"
       Set-Reg $c "DisableWindowsSpotlightFeatures" 1
       Set-Reg $c "DisableSpotlightCollectionOnDesktop" 1
   }
   Undo={
       $c = "HKCU:\Software\Policies\Microsoft\Windows\CloudContent"
       Remove-Reg $c "DisableWindowsSpotlightFeatures"
       Remove-Reg $c "DisableSpotlightCollectionOnDesktop"
   }
},

# ===== YAPAY ZEKA =====
@{ Name="Copilot'u Kapat"; Rec=$true; Cat="Yapay Zeka"
   Desc="Windows Copilot'u politika ile devre disi birakir."
   Apply={
       Set-Reg "HKCU:\Software\Policies\Microsoft\Windows\WindowsCopilot" "TurnOffWindowsCopilot" 1
       Set-Reg "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsCopilot" "TurnOffWindowsCopilot" 1
   }
   Undo={
       Remove-Reg "HKCU:\Software\Policies\Microsoft\Windows\WindowsCopilot" "TurnOffWindowsCopilot"
       Remove-Reg "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsCopilot" "TurnOffWindowsCopilot"
   }
},

@{ Name="Windows Recall'u Kapat"; Rec=$true; Cat="Yapay Zeka"
   Desc="Ekran goruntulerini periyodik kaydeden Recall ozelligini ve AI veri analizini kapatir."
   Apply={
       Set-Reg "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI" "DisableAIDataAnalysis" 1
       Set-Reg "HKCU:\Software\Policies\Microsoft\Windows\WindowsAI" "DisableAIDataAnalysis" 1
   }
   Undo={
       Remove-Reg "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI" "DisableAIDataAnalysis"
       Remove-Reg "HKCU:\Software\Policies\Microsoft\Windows\WindowsAI" "DisableAIDataAnalysis"
   }
},

@{ Name="Click to Do'yu Kapat"; Rec=$false; Cat="Yapay Zeka"
   Desc="Ekrandaki icerige gore AI eylemleri sunan Click to Do ozelligini kapatir."
   Apply={ Set-Reg "HKCU:\Software\Policies\Microsoft\Windows\WindowsAI" "DisableClickToDo" 1 }
   Undo={ Remove-Reg "HKCU:\Software\Policies\Microsoft\Windows\WindowsAI" "DisableClickToDo" }
},

@{ Name="Paint AI Ozelliklerini Kapat"; Rec=$false; Cat="Yapay Zeka"
   Desc="Paint'teki Cocreator, Generative Fill ve Image Creator ozelliklerini kapatir."
   Apply={
       $p = "HKLM:\SOFTWARE\Policies\Microsoft\Windows\Paint"
       Set-Reg $p "DisableCocreator" 1
       Set-Reg $p "DisableGenerativeFill" 1
       Set-Reg $p "DisableImageCreator" 1
   }
   Undo={
       $p = "HKLM:\SOFTWARE\Policies\Microsoft\Windows\Paint"
       Remove-Reg $p "DisableCocreator"
       Remove-Reg $p "DisableGenerativeFill"
       Remove-Reg $p "DisableImageCreator"
   }
},

@{ Name="Not Defteri AI Ozelliklerini Kapat"; Rec=$false; Cat="Yapay Zeka"
   Desc="Not Defteri'ndeki yapay zeka yazma/ozetleme ozelliklerini kapatir."
   Apply={ Set-Reg "HKLM:\SOFTWARE\Policies\WindowsNotepad" "DisableAIFeatures" 1 }
   Undo={ Remove-Reg "HKLM:\SOFTWARE\Policies\WindowsNotepad" "DisableAIFeatures" }
},

# ===== GORUNUM VE ARAYUZ =====
@{ Name="Karanlik Modu Ac"; Rec=$false; Cat="Gorunum ve Arayuz"
   Desc="Windows ve uygulamalar icin karanlik temayi etkinlestirir."
   Apply={
       Set-Reg "HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize" "AppsUseLightTheme" 0
       Set-Reg "HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize" "SystemUsesLightTheme" 0
   }
   Undo={
       Set-Reg "HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize" "AppsUseLightTheme" 1
       Set-Reg "HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize" "SystemUsesLightTheme" 1
   }
},

@{ Name="Seffaflik Efektlerini Kapat"; Rec=$true; Cat="Gorunum ve Arayuz"
   Desc="Arayuz seffafligi GPU kullanir. Kapatinca hafifler."
   Apply={ Set-Reg "HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize" "EnableTransparency" 0 }
   Undo={ Set-Reg "HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize" "EnableTransparency" 1 }
},

@{ Name="Pencere Animasyonlarini Kapat"; Rec=$false; Cat="Gorunum ve Arayuz"
   Desc="Kucult/buyut animasyonlarini ve gorev cubugu animasyonlarini kapatir, arayuz daha cevik hissettirir."
   Ex=$true
   Apply={
       Set-Reg "HKCU:\Control Panel\Desktop\WindowMetrics" "MinAnimate" "0" "String"
       Set-Reg $ExplorerAdv "TaskbarAnimations" 0
   }
   Undo={
       Set-Reg "HKCU:\Control Panel\Desktop\WindowMetrics" "MinAnimate" "1" "String"
       Set-Reg $ExplorerAdv "TaskbarAnimations" 1
   }
},

@{ Name="Gorev Cubugunu Sola Hizala"; Rec=$false; Cat="Gorunum ve Arayuz"
   Desc="Baslat butonunu ve simgeleri Windows 10 gibi sola alir."
   Ex=$true
   Apply={ Set-Reg $ExplorerAdv "TaskbarAl" 0 }
   Undo={ Set-Reg $ExplorerAdv "TaskbarAl" 1 }
},

@{ Name="Gorev Gorunumu (Task View) Butonunu Gizle"; Rec=$false; Cat="Gorunum ve Arayuz"
   Desc="Gorev cubugundaki masaustu degistirme butonunu kaldirir."
   Ex=$true
   Apply={ Set-Reg $ExplorerAdv "ShowTaskViewButton" 0 }
   Undo={ Set-Reg $ExplorerAdv "ShowTaskViewButton" 1 }
},

@{ Name="Gorev Cubugu Arama Kutusunu Gizle"; Rec=$false; Cat="Gorunum ve Arayuz"
   Desc="Gorev cubugundaki arama kutusu/simgesini kaldirir."
   Ex=$true
   Apply={ Set-Reg "HKCU:\Software\Microsoft\Windows\CurrentVersion\Search" "SearchboxTaskbarMode" 0 }
   Undo={ Set-Reg "HKCU:\Software\Microsoft\Windows\CurrentVersion\Search" "SearchboxTaskbarMode" 1 }
},

@{ Name="Widgets'i Kapat"; Rec=$true; Cat="Gorunum ve Arayuz"
   Desc="Hava durumu/haber panelini (Widgets) devre disi birakir, arka planda RAM yemesini engeller."
   Ex=$true
   Apply={ Set-Reg "HKLM:\SOFTWARE\Policies\Microsoft\Dsh" "AllowNewsAndInterests" 0 }
   Undo={ Remove-Reg "HKLM:\SOFTWARE\Policies\Microsoft\Dsh" "AllowNewsAndInterests" }
},

@{ Name="Gorev Cubugundaki Chat (Teams) Simgesini Gizle"; Rec=$true; Cat="Gorunum ve Arayuz"
   Desc="Gorev cubugundan Chat / Teams simgesini kaldirir."
   Ex=$true
   Apply={ Set-Reg "HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Chat" "ChatIcon" 3 }
   Undo={ Remove-Reg "HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Chat" "ChatIcon" }
},

@{ Name="Gorev Cubugunda 'Gorevi Sonlandir' Ac"; Rec=$false; Cat="Gorunum ve Arayuz"
   Desc="Gorev cubugundaki bir uygulamaya sag tiklayip dogrudan 'Gorevi sonlandir' secmeni saglar."
   Ex=$true
   Apply={ Set-Reg "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced\TaskbarDeveloperSettings" "TaskbarEndTask" 1 }
   Undo={ Set-Reg "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced\TaskbarDeveloperSettings" "TaskbarEndTask" 0 }
},

@{ Name="Klasik Sag Tik Menusu (Windows 10 gibi)"; Rec=$false; Cat="Gorunum ve Arayuz"
   Desc="'Daha fazla secenek goster' tiklamasina gerek birakmadan tam sag tik menusunu getirir."
   Ex=$true
   Apply={
       $k = "HKCU:\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}\InprocServer32"
       New-Item -Path $k -Force -Value "" | Out-Null
   }
   Undo={ Remove-Item -Path "HKCU:\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}" -Recurse -Force -ErrorAction SilentlyContinue }
},

# ===== DOSYA GEZGINI =====
@{ Name="Gizli Dosya ve Klasorleri Goster"; Rec=$false; Cat="Dosya Gezgini"
   Desc="Dosya Gezgini'nde gizli dosya ve klasorleri gorunur yapar."
   Ex=$true
   Apply={ Set-Reg $ExplorerAdv "Hidden" 1 }
   Undo={ Set-Reg $ExplorerAdv "Hidden" 2 }
},

@{ Name="Dosya Uzantilarini Goster"; Rec=$true; Cat="Dosya Gezgini"
   Desc=".exe, .txt gibi uzantilari gosterir (sahte dosyalari fark etmek icin guvenlik acisindan da faydali)."
   Ex=$true
   Apply={ Set-Reg $ExplorerAdv "HideFileExt" 0 }
   Undo={ Set-Reg $ExplorerAdv "HideFileExt" 1 }
},

@{ Name="Dosya Gezgini 'Bu Bilgisayar'da Acilsin"; Rec=$false; Cat="Dosya Gezgini"
   Desc="Dosya Gezgini'ni acinca Ana Sayfa yerine Bu Bilgisayar gorunur."
   Ex=$true
   Apply={ Set-Reg $ExplorerAdv "LaunchTo" 1 }
   Undo={ Set-Reg $ExplorerAdv "LaunchTo" 2 }
},

@{ Name="Galeri'yi Dosya Gezgini'nden Gizle"; Rec=$false; Cat="Dosya Gezgini"
   Desc="Sol paneldeki Galeri girdisini kaldirir."
   Ex=$true
   Apply={ Set-Reg "HKCU:\Software\Classes\CLSID\{e88865ea-0e1c-4e20-9aa6-edcd0212c87c}" "System.IsPinnedToNameSpaceTree" 0 }
   Undo={ Remove-Reg "HKCU:\Software\Classes\CLSID\{e88865ea-0e1c-4e20-9aa6-edcd0212c87c}" "System.IsPinnedToNameSpaceTree" }
},

# ===== WINDOWS UPDATE VE SISTEM =====
@{ Name="Guncelleme Sonrasi Otomatik Yeniden Baslatmayi Engelle"; Rec=$true; Cat="Windows Update ve Sistem"
   Desc="Oturum aciksa Windows Update'in bilgisayari kendiliginden yeniden baslatmasini engeller."
   Apply={ Set-Reg "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU" "NoAutoRebootWithLoggedOnUsers" 1 }
   Undo={ Remove-Reg "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU" "NoAutoRebootWithLoggedOnUsers" }
},

@{ Name="Windows Update ile Surucu Guncellemelerini Kapat"; Rec=$false; Cat="Windows Update ve Sistem"
   Desc="Windows Update'in ekran karti vb. suruculeri kendi basina degistirmesini engeller."
   Apply={ Set-Reg "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate" "ExcludeWUDriversInQualityUpdate" 1 }
   Undo={ Remove-Reg "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate" "ExcludeWUDriversInQualityUpdate" }
},

@{ Name="BitLocker Otomatik Sifrelemeyi Kapat"; Rec=$false; Cat="Windows Update ve Sistem"
   Desc="Yeni kurulumlarda cihaz sifrelemesinin otomatik acilmasini engeller (performans icin)."
   Apply={ Set-Reg "HKLM:\SYSTEM\CurrentControlSet\Control\BitLocker" "PreventDeviceEncryption" 1 }
   Undo={ Set-Reg "HKLM:\SYSTEM\CurrentControlSet\Control\BitLocker" "PreventDeviceEncryption" 0 }
},

@{ Name="Depolama Algilayicisi'ni (Storage Sense) Kapat"; Rec=$false; Cat="Windows Update ve Sistem"
   Desc="Windows'un kendi kendine dosya silmesini/temizlik yapmasini kapatir."
   Apply={ Set-Reg "HKCU:\Software\Microsoft\Windows\CurrentVersion\StorageSense\Parameters\StoragePolicy" "01" 0 }
   Undo={ Set-Reg "HKCU:\Software\Microsoft\Windows\CurrentVersion\StorageSense\Parameters\StoragePolicy" "01" 1 }
},

@{ Name="Ayarlar Ana Sayfasini Gizle"; Rec=$false; Cat="Windows Update ve Sistem"
   Desc="Ayarlar uygulamasindaki reklam/oneri dolu 'Ana Sayfa' sayfasini gizler."
   Apply={ Set-Reg "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Explorer" "SettingsPageVisibility" "hide:home" "String" }
   Undo={ Remove-Reg "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Explorer" "SettingsPageVisibility" }
},

# ===== NVIDIA =====
@{ Name="NVIDIA 3D Ayarlari (Performans)"; Rec=$false; Cat="NVIDIA"
   Desc="Dusuk Gecikme: Acik, Guc: Maksimum performans, Doku: Yuksek performans, Shader onbellegi: 10 GB, V-Sync: Kapali. Laptopta isi ve pil tuketimi artar. Geri Al bu ayarlari NVIDIA varsayilanina dondurur."
   Apply={ Set-NvidiaProfile $false }
   Undo={ Set-NvidiaProfile $true }
},

# ===== ARKA PLAN =====
@{ Name="Edge Arka Planda Calismasin"; Rec=$true; Cat="Arka Plan"
   Desc="Edge kapaliyken arkada kalan islemleri ve 'Baslangic hizlandirma'yi kapatir. Edge normal calisir."
   Apply={
       Set-Reg "HKLM:\SOFTWARE\Policies\Microsoft\Edge" "StartupBoostEnabled" 0
       Set-Reg "HKLM:\SOFTWARE\Policies\Microsoft\Edge" "BackgroundModeEnabled" 0
   }
   Undo={
       Remove-Reg "HKLM:\SOFTWARE\Policies\Microsoft\Edge" "StartupBoostEnabled"
       Remove-Reg "HKLM:\SOFTWARE\Policies\Microsoft\Edge" "BackgroundModeEnabled"
   }
},

@{ Name="Kullanilmayan Servisleri Kapat"; Rec=$true; Cat="Arka Plan"
   Desc="Cevrimdisi Haritalar, Magaza Demo, Faks, Media Player Ag Paylasimi ve Uzak Kayit Defteri. Eski halleri yedeklenir."
   Apply={
       $bk = "HKCU:\Software\PloyeX\ServiceBackup"
       foreach ($n in "MapsBroker","RetailDemo","Fax","WMPNetworkSvc","RemoteRegistry") {
           $key = "HKLM:\SYSTEM\CurrentControlSet\Services\$n"
           if (-not (Test-Path $key)) { continue }
           $old = (Get-ItemProperty $key).Start
           if (-not (Test-Path $bk) -or $null -eq (Get-ItemProperty $bk).$n) { Set-Reg $bk $n $old }
           Stop-Service $n -Force -ErrorAction SilentlyContinue
           Set-Service $n -StartupType Disabled
       }
   }
   Undo={
       $bk = "HKCU:\Software\PloyeX\ServiceBackup"
       if (-not (Test-Path $bk)) { return }
       foreach ($n in "MapsBroker","RetailDemo","Fax","WMPNetworkSvc","RemoteRegistry") {
           $old = (Get-ItemProperty $bk).$n
           if ($null -ne $old) { Set-Reg "HKLM:\SYSTEM\CurrentControlSet\Services\$n" "Start" $old }
       }
   }
},

# ===== TEMIZLIK =====
@{ Name="Gecici Dosyalari Temizle"; Rec=$true; Cat="Temizlik"
   Desc="Temp klasorlerindeki gereksiz dosyalari siler. (Geri alinamaz, zararsizdir)"
   Apply={
       Remove-Item "$env:TEMP\*" -Recurse -Force -ErrorAction SilentlyContinue
       Remove-Item "$env:WINDIR\Temp\*" -Recurse -Force -ErrorAction SilentlyContinue
   }
   Undo={ }
},

@{ Name="Gereksiz Windows Uygulamalarini Kaldir"; Rec=$false; Cat="Temizlik"
   Desc="Haberler, Hava Durumu, Solitaire, Clipchamp, Teams, Feedback Hub vb. onyuklu uygulamalari kaldirir. (Geri almak icin Store'dan tekrar kurulur. Windows PowerShell 5.1 ister)"
   Apply={
       if ($PSVersionTable.PSEdition -eq 'Core') { throw "Bu islem Windows PowerShell 5.1 (powershell.exe) ile calismalidir." }
       $junk = @("Microsoft.BingNews","Microsoft.BingWeather","Microsoft.BingSearch","Microsoft.GetHelp","Microsoft.Getstarted",
                 "Microsoft.MicrosoftOfficeHub","Microsoft.MicrosoftSolitaireCollection","Microsoft.MixedReality.Portal",
                 "Microsoft.People","Microsoft.WindowsFeedbackHub","Microsoft.ZuneMusic","Microsoft.ZuneVideo",
                 "Clipchamp.Clipchamp","Microsoft.549981C3F5F10","MicrosoftTeams","Microsoft.YourPhone",
                 "Microsoft.PowerAutomateDesktop","Microsoft.Todos")
       foreach ($a in $junk) {
           Get-AppxPackage -Name $a -AllUsers -ErrorAction SilentlyContinue | Remove-AppxPackage -AllUsers -ErrorAction SilentlyContinue
           Get-AppxProvisionedPackage -Online -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName -eq $a } |
               Remove-AppxProvisionedPackage -Online -ErrorAction SilentlyContinue | Out-Null
       }
   }
   Undo={ }
},

# ===== OPSIYONEL =====
@{ Name="Tam Ekran Optimizasyonlarini Kapat"; Rec=$false; Cat="Opsiyonel"
   Desc="Bazi oyunlarda input lag azaltir, bazilarinda fark etmez."
   Apply={
       Set-Reg "HKCU:\System\GameConfigStore" "GameDVR_FSEBehaviorMode" 2
       Set-Reg "HKCU:\System\GameConfigStore" "GameDVR_HonorUserFSEBehaviorMode" 1
   }
   Undo={
       Remove-Reg "HKCU:\System\GameConfigStore" "GameDVR_FSEBehaviorMode"
       Remove-Reg "HKCU:\System\GameConfigStore" "GameDVR_HonorUserFSEBehaviorMode"
   }
},

@{ Name="Hazirda Bekletmeyi (Hibernate) Kapat"; Rec=$false; Cat="Opsiyonel"
   Desc="hiberfil.sys dosyasini siler, disk alani acar. Hizli Baslat da kapanir."
   Apply={ powercfg /h off }
   Undo={ powercfg /h on }
},

@{ Name="Windows Sandbox'i Etkinlestir"; Rec=$false; Cat="Opsiyonel"
   Desc="Guvenli, gecici bir Windows ortami (Pro/Enterprise gerekir). Yeniden baslatma ister."
   Apply={ Enable-WindowsOptionalFeature -Online -FeatureName "Containers-DisposableClientVM" -All -NoRestart | Out-Null }
   Undo={ Disable-WindowsOptionalFeature -Online -FeatureName "Containers-DisposableClientVM" -NoRestart | Out-Null }
},

@{ Name="Linux icin Windows Alt Sistemi (WSL) Etkinlestir"; Rec=$false; Cat="Opsiyonel"
   Desc="Windows icinde Linux calistirmak icin gereken bilesenleri acar. Yeniden baslatma ister."
   Apply={
       Enable-WindowsOptionalFeature -Online -FeatureName "Microsoft-Windows-Subsystem-Linux" -All -NoRestart | Out-Null
       Enable-WindowsOptionalFeature -Online -FeatureName "VirtualMachinePlatform" -All -NoRestart | Out-Null
   }
   Undo={ Disable-WindowsOptionalFeature -Online -FeatureName "Microsoft-Windows-Subsystem-Linux" -NoRestart | Out-Null }
}

)

# ---------- Program listesi (winget) ----------
$Apps = @(
    @{ Cat="Runtime Paketleri"; Name="Visual C++ 2005 x86"; Id="Microsoft.VCRedist.2005.x86" },
    @{ Cat="Runtime Paketleri"; Name="Visual C++ 2005 x64"; Id="Microsoft.VCRedist.2005.x64" },
    @{ Cat="Runtime Paketleri"; Name="Visual C++ 2008 x86"; Id="Microsoft.VCRedist.2008.x86" },
    @{ Cat="Runtime Paketleri"; Name="Visual C++ 2008 x64"; Id="Microsoft.VCRedist.2008.x64" },
    @{ Cat="Runtime Paketleri"; Name="Visual C++ 2010 x86"; Id="Microsoft.VCRedist.2010.x86" },
    @{ Cat="Runtime Paketleri"; Name="Visual C++ 2010 x64"; Id="Microsoft.VCRedist.2010.x64" },
    @{ Cat="Runtime Paketleri"; Name="Visual C++ 2012 x86"; Id="Microsoft.VCRedist.2012.x86" },
    @{ Cat="Runtime Paketleri"; Name="Visual C++ 2012 x64"; Id="Microsoft.VCRedist.2012.x64" },
    @{ Cat="Runtime Paketleri"; Name="Visual C++ 2013 x86"; Id="Microsoft.VCRedist.2013.x86" },
    @{ Cat="Runtime Paketleri"; Name="Visual C++ 2013 x64"; Id="Microsoft.VCRedist.2013.x64" },
    @{ Cat="Runtime Paketleri"; Name="Visual C++ 2015-2022 x86"; Id="Microsoft.VCRedist.2015+.x86" },
    @{ Cat="Runtime Paketleri"; Name="Visual C++ 2015-2022 x64"; Id="Microsoft.VCRedist.2015+.x64" },
    @{ Cat="Runtime Paketleri"; Name="DirectX (eski oyunlar)"; Id="Microsoft.DirectX"; Type="directx" },
    @{ Cat="Runtime Paketleri"; Name=".NET Framework 3.5"; Id="NetFx3"; Type="netfx3" },
    @{ Cat="Runtime Paketleri"; Name=".NET 8 Desktop"; Id="Microsoft.DotNet.DesktopRuntime.8" },
    @{ Cat="Runtime Paketleri"; Name=".NET 10 Desktop"; Id="Microsoft.DotNet.DesktopRuntime.10" },
    @{ Cat="Runtime Paketleri"; Name="XNA Framework 4.0"; Id="Microsoft.XNARedist" },
    @{ Cat="Runtime Paketleri"; Name="Java 8"; Id="Oracle.JavaRuntimeEnvironment" },
    @{ Cat="Runtime Paketleri"; Name="WinRAR"; Id="RARLab.WinRAR" },

    @{ Cat="Tarayicilar"; Name="Google Chrome";      Id="Google.Chrome" },
    @{ Cat="Tarayicilar"; Name="Mozilla Firefox";    Id="Mozilla.Firefox" },
    @{ Cat="Tarayicilar"; Name="Brave";              Id="Brave.Brave" },

    @{ Cat="Oyun ve Yayin"; Name="Steam";            Id="Valve.Steam" },
    @{ Cat="Oyun ve Yayin"; Name="Epic Games";       Id="EpicGames.EpicGamesLauncher" },
    @{ Cat="Oyun ve Yayin"; Name="Discord";          Id="Discord.Discord" },
    @{ Cat="Oyun ve Yayin"; Name="EA app";           Id="ElectronicArts.EADesktop" },
    @{ Cat="Oyun ve Yayin"; Name="Ubisoft Connect";  Id="Ubisoft.Connect" },
    @{ Cat="Oyun ve Yayin"; Name="Battle.net";       Id="Blizzard.BattleNet"; Args="--location `"${env:ProgramFiles(x86)}\Battle.net`"" },
    @{ Cat="Oyun ve Yayin"; Name="Riot (Valorant EU/TR)"; Id="RiotGames.Valorant.EU" },
    @{ Cat="Oyun ve Yayin"; Name="MSI Afterburner";  Id="Guru3D.Afterburner" },
    @{ Cat="Oyun ve Yayin"; Name="OBS Studio";       Id="OBSProject.OBSStudio" },

    @{ Cat="Donanim Izleme"; Name="HWiNFO";          Id="REALiX.HWiNFO" },
    @{ Cat="Donanim Izleme"; Name="CPU-Z";           Id="CPUID.CPU-Z" },
    @{ Cat="Donanim Izleme"; Name="GPU-Z";           Id="TechPowerUp.GPU-Z" },
    @{ Cat="Donanim Izleme"; Name="CrystalDiskInfo"; Id="CrystalDewWorld.CrystalDiskInfo" },

    @{ Cat="Araclar"; Name="7-Zip";                  Id="7zip.7zip" },
    @{ Cat="Araclar"; Name="VLC Media Player";       Id="VideoLAN.VLC" },
    @{ Cat="Araclar"; Name="Notepad++";              Id="Notepad++.Notepad++" },
    @{ Cat="Araclar"; Name="Visual Studio Code";     Id="Microsoft.VisualStudioCode" },
    @{ Cat="Araclar"; Name="PowerToys";              Id="Microsoft.PowerToys" },
    @{ Cat="Araclar"; Name="Everything";             Id="voidtools.Everything" },
    @{ Cat="Araclar"; Name="Telegram";               Id="Telegram.TelegramDesktop" },
    @{ Cat="Araclar"; Name="Spotify";                Id="Spotify.Spotify" }
)

# ---------- Tema tanimlari ----------
$Themes = [ordered]@{
    "Gece"     = @{ Bg="#0B0E14"; Sidebar="#0E121A"; Card="#131822"; CardHover="#161C28"; Line="#1D2330"; Log="#080A0F"; Surface="#1E2431"; ToggleOff="#252B38" }
    "AMOLED"   = @{ Bg="#000000"; Sidebar="#050505"; Card="#0D0D0D"; CardHover="#131313"; Line="#1C1C1C"; Log="#000000"; Surface="#1A1A1A"; ToggleOff="#262626" }
    "Gri"      = @{ Bg="#16181D"; Sidebar="#1B1E24"; Card="#21242C"; CardHover="#272B34"; Line="#2D313A"; Log="#101216"; Surface="#2D313A"; ToggleOff="#3A3F4B" }
    "Mor Gece" = @{ Bg="#0E0B16"; Sidebar="#120F1D"; Card="#181325"; CardHover="#1E182E"; Line="#272038"; Log="#0A0810"; Surface="#2A2340"; ToggleOff="#332B4A" }
}
$Theme = @{ Accent = "#22D3EE"; Bg = "Gece" }
$ThemeFile = Join-Path $env:LOCALAPPDATA "PloyeX\theme.json"

# ---------- Arayuz (XAML) ----------
# mmiittrr00
[xml]$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        xmlns:shell="clr-namespace:System.Windows.Shell;assembly=PresentationFramework"
        Title="PloyeX" Width="1040" Height="760" MinWidth="900" MinHeight="620"
        WindowStartupLocation="CenterScreen" WindowStyle="None" ResizeMode="CanMinimize"
        Background="{DynamicResource BgBrush}" Foreground="White" FontFamily="Segoe UI">

  <shell:WindowChrome.WindowChrome>
    <shell:WindowChrome CaptionHeight="46" CornerRadius="0" GlassFrameThickness="0"
                        UseAeroCaptionButtons="False" ResizeBorderThickness="0"/>
  </shell:WindowChrome.WindowChrome>

  <Window.Resources>
    <!-- Dinamik renkler (Ayarlar sekmesinden degistirilir) -->
    <SolidColorBrush x:Key="AccentBrush"    Color="#22D3EE"/>
    <SolidColorBrush x:Key="AccentDimBrush" Color="#10303A"/>
    <SolidColorBrush x:Key="AccentOnBrush"  Color="#06222A"/>
    <SolidColorBrush x:Key="HoverLineBrush" Color="#2F7C8C"/>
    <SolidColorBrush x:Key="BgBrush"        Color="#0B0E14"/>
    <SolidColorBrush x:Key="SidebarBrush"   Color="#0E121A"/>
    <SolidColorBrush x:Key="CardBrush"      Color="#131822"/>
    <SolidColorBrush x:Key="CardHoverBrush" Color="#161C28"/>
    <SolidColorBrush x:Key="LineBrush"      Color="#1D2330"/>
    <SolidColorBrush x:Key="LogBrush"       Color="#080A0F"/>
    <SolidColorBrush x:Key="SurfaceBrush"   Color="#1E2431"/>
    <SolidColorBrush x:Key="ToggleOffBrush" Color="#252B38"/>

    <!-- Ince, modern scrollbar -->
    <Style TargetType="ScrollBar">
      <Setter Property="Width" Value="9"/>
      <Setter Property="Background" Value="Transparent"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ScrollBar">
            <Grid Background="Transparent">
              <Track x:Name="PART_Track" IsDirectionReversed="True">
                <Track.Thumb>
                  <Thumb>
                    <Thumb.Template>
                      <ControlTemplate TargetType="Thumb">
                        <Border Background="{DynamicResource ToggleOffBrush}" CornerRadius="4" Margin="1"/>
                      </ControlTemplate>
                    </Thumb.Template>
                  </Thumb>
                </Track.Thumb>
              </Track>
            </Grid>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <!-- Toggle anahtar (CheckBox) -->
    <Style x:Key="Toggle" TargetType="CheckBox">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="CheckBox">
            <Grid Background="Transparent">
              <Grid.ColumnDefinitions>
                <ColumnDefinition Width="Auto"/>
                <ColumnDefinition Width="*"/>
              </Grid.ColumnDefinitions>
              <Border x:Name="Track" Width="40" Height="22" CornerRadius="11" Background="{DynamicResource ToggleOffBrush}"
                      VerticalAlignment="Top" Margin="0,1,14,0">
                <Ellipse x:Name="Knob" Width="16" Height="16" Fill="#9CA3AF"
                         HorizontalAlignment="Left" Margin="3,0,0,0"/>
              </Border>
              <ContentPresenter Grid.Column="1" VerticalAlignment="Center"/>
            </Grid>
            <ControlTemplate.Triggers>
              <Trigger Property="IsChecked" Value="True">
                <Setter TargetName="Track" Property="Background" Value="{DynamicResource AccentBrush}"/>
                <Setter TargetName="Knob" Property="HorizontalAlignment" Value="Right"/>
                <Setter TargetName="Knob" Property="Margin" Value="0,0,3,0"/>
                <Setter TargetName="Knob" Property="Fill" Value="{DynamicResource AccentOnBrush}"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <!-- Kart -->
    <Style x:Key="Card" TargetType="Border">
      <Setter Property="Background" Value="{DynamicResource CardBrush}"/>
      <Setter Property="BorderBrush" Value="{DynamicResource LineBrush}"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="CornerRadius" Value="10"/>
      <Setter Property="Padding" Value="16,13"/>
      <Setter Property="Margin" Value="0,0,0,8"/>
      <Style.Triggers>
        <Trigger Property="IsMouseOver" Value="True">
          <Setter Property="BorderBrush" Value="{DynamicResource HoverLineBrush}"/>
          <Setter Property="Background" Value="{DynamicResource CardHoverBrush}"/>
        </Trigger>
      </Style.Triggers>
    </Style>

    <!-- Yuvarlak buton -->
    <Style x:Key="Btn" TargetType="Button">
      <Setter Property="Foreground" Value="White"/>
      <Setter Property="Background" Value="{DynamicResource SurfaceBrush}"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="FontSize" Value="13"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Padding" Value="18,9"/>
      <Setter Property="Margin" Value="0,0,8,0"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="Bd" Background="{TemplateBinding Background}" CornerRadius="8"
                    Padding="{TemplateBinding Padding}">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="Bd" Property="Opacity" Value="0.82"/>
              </Trigger>
              <Trigger Property="IsEnabled" Value="False">
                <Setter TargetName="Bd" Property="Opacity" Value="0.35"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <!-- Renk yuvarlagi -->
    <Style x:Key="Swatch" TargetType="Button">
      <Setter Property="Width" Value="38"/>
      <Setter Property="Height" Value="38"/>
      <Setter Property="Margin" Value="0,0,10,10"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Grid>
              <Ellipse x:Name="Ring" Stroke="Transparent" StrokeThickness="2"/>
              <Ellipse Fill="{TemplateBinding Background}" Margin="5"/>
            </Grid>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="Ring" Property="Stroke" Value="White"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <!-- Baslik cubugu butonlari -->
    <Style x:Key="TitleBtn" TargetType="Button">
      <Setter Property="Width" Value="46"/>
      <Setter Property="Foreground" Value="#9CA3AF"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="Bd" Background="Transparent">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="Bd" Property="Background" Value="{DynamicResource SurfaceBrush}"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="CloseBtn" TargetType="Button">
      <Setter Property="Width" Value="46"/>
      <Setter Property="Foreground" Value="#9CA3AF"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="Bd" Background="Transparent">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="Bd" Property="Background" Value="#E5484D"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <!-- Sol menu -->
    <Style x:Key="Nav" TargetType="RadioButton">
      <Setter Property="Foreground" Value="#9CA3AF"/>
      <Setter Property="FontSize" Value="14"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Margin" Value="0,0,0,4"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="RadioButton">
            <Border x:Name="Bd" CornerRadius="8" Padding="14,11" Background="Transparent">
              <ContentPresenter VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="Bd" Property="Background" Value="{DynamicResource CardBrush}"/>
              </Trigger>
              <Trigger Property="IsChecked" Value="True">
                <Setter TargetName="Bd" Property="Background" Value="{DynamicResource AccentDimBrush}"/>
                <Setter Property="Foreground" Value="{DynamicResource AccentBrush}"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
  </Window.Resources>

  <Border BorderBrush="{DynamicResource LineBrush}" BorderThickness="1">
    <Grid>
      <Grid.RowDefinitions>
        <RowDefinition Height="46"/>
        <RowDefinition Height="*"/>
        <RowDefinition Height="170"/>
      </Grid.RowDefinitions>

      <!-- Baslik cubugu -->
      <Grid Grid.Row="0" Background="{DynamicResource BgBrush}">
        <StackPanel Orientation="Horizontal" VerticalAlignment="Center" Margin="20,0,0,0">
          <TextBlock Text="PloyeX" FontSize="20" FontWeight="Bold" Foreground="{DynamicResource AccentBrush}"/>
          <TextBlock Text="Performance Toolkit" FontSize="12" Foreground="#6B7280"
                     VerticalAlignment="Bottom" Margin="10,0,0,3"/>
        </StackPanel>
        <StackPanel Orientation="Horizontal" HorizontalAlignment="Right">
          <Button x:Name="BtnMin" Style="{StaticResource TitleBtn}" Content="&#x2014;"
                  shell:WindowChrome.IsHitTestVisibleInChrome="True"/>
          <Button x:Name="BtnClose" Style="{StaticResource CloseBtn}" Content="&#x2715;"
                  shell:WindowChrome.IsHitTestVisibleInChrome="True"/>
        </StackPanel>
      </Grid>

      <!-- Govde -->
      <Grid Grid.Row="1">
        <Grid.ColumnDefinitions>
          <ColumnDefinition Width="200"/>
          <ColumnDefinition Width="*"/>
        </Grid.ColumnDefinitions>

        <!-- Sidebar -->
        <Border Grid.Column="0" Background="{DynamicResource SidebarBrush}" BorderBrush="{DynamicResource LineBrush}" BorderThickness="0,0,1,0">
          <DockPanel Margin="14,16,14,14">
            <StackPanel DockPanel.Dock="Bottom">
              <TextBlock x:Name="WM" Visibility="Collapsed" Text=""/>
              <TextBlock x:Name="AdminTxt" Text="Yonetici olarak calisiyor" FontSize="11" Foreground="#4B5563"/>
              <TextBlock Text="PYX v2.2" FontSize="11" Foreground="#4B5563" Margin="0,2,0,0"/>
            </StackPanel>
            <StackPanel>
              <RadioButton x:Name="NavTweaks"   Style="{StaticResource Nav}" Content="Tweaks" IsChecked="True" GroupName="nav"/>
              <RadioButton x:Name="NavGames"    Style="{StaticResource Nav}" Content="Oyunlar" GroupName="nav"/>
              <RadioButton x:Name="NavQuick"    Style="{StaticResource Nav}" Content="Hizli Kurulum" GroupName="nav"/>
              <RadioButton x:Name="NavApps"     Style="{StaticResource Nav}" Content="Programlar" GroupName="nav"/>
              <RadioButton x:Name="NavBg"       Style="{StaticResource Nav}" Content="Arka Plan" GroupName="nav"/>
              <RadioButton x:Name="NavScan"     Style="{StaticResource Nav}" Content="Analiz" GroupName="nav"/>
              <RadioButton x:Name="NavSys"      Style="{StaticResource Nav}" Content="Sistem" GroupName="nav"/>
              <RadioButton x:Name="NavSettings" Style="{StaticResource Nav}" Content="Ayarlar" GroupName="nav"/>
            </StackPanel>
          </DockPanel>
        </Border>

        <!-- Sayfalar -->
        <Grid Grid.Column="1" Margin="22,18,22,16">

          <!-- TWEAKS -->
          <Grid x:Name="PageTweaks">
            <Grid.RowDefinitions>
              <RowDefinition Height="Auto"/>
              <RowDefinition Height="*"/>
              <RowDefinition Height="Auto"/>
            </Grid.RowDefinitions>
            <Grid Grid.Row="0" Margin="0,0,0,12">
              <Grid.ColumnDefinitions>
                <ColumnDefinition Width="*"/>
                <ColumnDefinition Width="260"/>
              </Grid.ColumnDefinitions>
              <StackPanel>
                <TextBlock x:Name="WelcomeTxt" Text="Hosgeldin" FontSize="24" FontWeight="Bold" TextTrimming="CharacterEllipsis"/>
                <TextBlock Text="Istedigin ayarlari ac, Uygula'ya bas. Hepsi Geri Al ile eski haline donebilir."
                           Foreground="#9CA3AF" Margin="0,2,0,0"/>
              </StackPanel>
              <Border Grid.Column="1" Background="{DynamicResource CardBrush}" BorderBrush="{DynamicResource LineBrush}" BorderThickness="1"
                      CornerRadius="8" Height="36" VerticalAlignment="Center">
                <Grid>
                  <TextBox x:Name="SearchBox" Background="Transparent" BorderThickness="0" Foreground="White"
                           CaretBrush="White" VerticalContentAlignment="Center" Padding="12,0" FontSize="13"/>
                  <TextBlock x:Name="SearchHint" Text="Ara..." Foreground="#4B5563" IsHitTestVisible="False"
                             VerticalAlignment="Center" Margin="13,0,0,0"/>
                </Grid>
              </Border>
            </Grid>
            <ScrollViewer Grid.Row="1" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled">
              <StackPanel x:Name="TweakList" Margin="0,0,12,0"/>
            </ScrollViewer>
            <StackPanel Grid.Row="2" Orientation="Horizontal" Margin="0,12,0,0">
              <Button x:Name="BtnApply" Style="{StaticResource Btn}" Content="Uygula" Background="{DynamicResource AccentBrush}" Foreground="{DynamicResource AccentOnBrush}" Width="120"/>
              <Button x:Name="BtnUndo"  Style="{StaticResource Btn}" Content="Geri Al" Background="#374151"/>
              <Button x:Name="BtnRec"   Style="{StaticResource Btn}" Content="Onerilenleri Sec"/>
              <Button x:Name="BtnNone"  Style="{StaticResource Btn}" Content="Secimi Temizle"/>
            </StackPanel>
          </Grid>

          <!-- PROGRAMLAR -->
          <Grid x:Name="PageApps" Visibility="Collapsed">
            <Grid.RowDefinitions>
              <RowDefinition Height="Auto"/>
              <RowDefinition Height="*"/>
              <RowDefinition Height="Auto"/>
            </Grid.RowDefinitions>
            <StackPanel Grid.Row="0" Margin="0,0,0,12">
              <TextBlock Text="Programlar" FontSize="24" FontWeight="Bold"/>
              <TextBlock Text="Secilen programlar winget ile sessizce kurulur veya kaldirilir."
                         Foreground="#9CA3AF" Margin="0,2,0,0"/>
            </StackPanel>
            <ScrollViewer Grid.Row="1" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled">
              <StackPanel x:Name="AppList" Margin="0,0,12,0"/>
            </ScrollViewer>
            <StackPanel Grid.Row="2" Orientation="Horizontal" Margin="0,12,0,0">
              <Button x:Name="BtnInstall"   Style="{StaticResource Btn}" Content="Yukle" Background="{DynamicResource AccentBrush}" Foreground="{DynamicResource AccentOnBrush}" Width="120"/>
              <Button x:Name="BtnUninstall" Style="{StaticResource Btn}" Content="Kaldir" Background="#374151"/>
              <Button x:Name="BtnAppNone"   Style="{StaticResource Btn}" Content="Secimi Temizle"/>
            </StackPanel>
          </Grid>

          <Grid x:Name="PageQuick" Visibility="Collapsed">
            <Grid.RowDefinitions>
              <RowDefinition Height="Auto"/>
              <RowDefinition Height="*"/>
              <RowDefinition Height="Auto"/>
            </Grid.RowDefinitions>
            <StackPanel Grid.Row="0" Margin="0,0,0,12">
              <TextBlock Text="Hizli Kurulum" FontSize="24" FontWeight="Bold"/>
              <TextBlock Text="Kurulu olanlar otomatik atlanir." Foreground="#9CA3AF" Margin="0,2,0,0" TextWrapping="Wrap"/>
            </StackPanel>
            <ScrollViewer Grid.Row="1" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled">
              <StackPanel Margin="0,0,12,0">
                <Border Style="{StaticResource Card}">
                  <DockPanel>
                    <Button x:Name="BtnRuntimes" DockPanel.Dock="Right" Style="{StaticResource Btn}" Content="Kur" Width="110" Margin="12,0,0,0"
                            VerticalAlignment="Center" Background="{DynamicResource AccentBrush}" Foreground="{DynamicResource AccentOnBrush}"/>
                    <StackPanel>
                      <TextBlock Text="All in One Runtimes" FontSize="14" FontWeight="SemiBold"/>
                      <TextBlock Text="Visual C++ 2005-2022, DirectX, .NET 3.5 / 8 / 10, XNA, Java 8 + WinRAR" Foreground="#9CA3AF" FontSize="12" TextWrapping="Wrap" Margin="0,3,0,0"/>
                    </StackPanel>
                  </DockPanel>
                </Border>
                <Border Style="{StaticResource Card}">
                  <DockPanel>
                    <Button x:Name="BtnGpu" DockPanel.Dock="Right" Style="{StaticResource Btn}" Content="Kur" Width="110" Margin="12,0,0,0"
                            VerticalAlignment="Center" Background="{DynamicResource AccentBrush}" Foreground="{DynamicResource AccentOnBrush}"/>
                    <StackPanel>
                      <TextBlock Text="Ekran Karti Yazilimi" FontSize="14" FontWeight="SemiBold"/>
                      <TextBlock Text="Kartina gore NVIDIA App, AMD Software veya Intel Driver Assistant." Foreground="#9CA3AF" FontSize="12" TextWrapping="Wrap" Margin="0,3,0,0"/>
                    </StackPanel>
                  </DockPanel>
                </Border>
                <Border Style="{StaticResource Card}">
                  <DockPanel>
                    <Button x:Name="BtnLaunchers" DockPanel.Dock="Right" Style="{StaticResource Btn}" Content="Kur" Width="110" Margin="12,0,0,0"
                            VerticalAlignment="Center" Background="{DynamicResource AccentBrush}" Foreground="{DynamicResource AccentOnBrush}"/>
                    <StackPanel>
                      <TextBlock Text="Oyun Platformlari" FontSize="14" FontWeight="SemiBold"/>
                      <TextBlock Text="Steam, Discord, Epic, EA, Ubisoft, Battle.net ve Riot." Foreground="#9CA3AF" FontSize="12" TextWrapping="Wrap" Margin="0,3,0,0"/>
                    </StackPanel>
                  </DockPanel>
                </Border>
                <Border Style="{StaticResource Card}">
                  <DockPanel>
                    <Button x:Name="BtnDrivers" DockPanel.Dock="Right" Style="{StaticResource Btn}" Content="Tara" Width="110" Margin="12,0,0,0"
                            VerticalAlignment="Center" Background="{DynamicResource AccentBrush}" Foreground="{DynamicResource AccentOnBrush}"/>
                    <StackPanel>
                      <TextBlock Text="Eksik Suruculer" FontSize="14" FontWeight="SemiBold"/>
                      <TextBlock Text="Once geri yukleme noktasi alir, sonra Windows Update uzerinden kurar." Foreground="#9CA3AF" FontSize="12" TextWrapping="Wrap" Margin="0,3,0,0"/>
                    </StackPanel>
                  </DockPanel>
                </Border>
              </StackPanel>
            </ScrollViewer>
            <WrapPanel Grid.Row="2" Margin="0,12,0,0">

            </WrapPanel>
          </Grid>
          <Grid x:Name="PageBg" Visibility="Collapsed">
            <Grid.RowDefinitions>
              <RowDefinition Height="Auto"/>
              <RowDefinition Height="*"/>
              <RowDefinition Height="Auto"/>
            </Grid.RowDefinitions>
            <StackPanel Grid.Row="0" Margin="0,0,0,12">
              <TextBlock Text="Arka Plan" FontSize="24" FontWeight="Bold"/>
              <TextBlock Text="Islem sayisini sistem ayarlarini bozmadan azalt." Foreground="#9CA3AF" Margin="0,2,0,0" TextWrapping="Wrap"/>
            </StackPanel>
            <ScrollViewer Grid.Row="1" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled">
              <StackPanel Margin="0,0,12,0">
                <TextBlock x:Name="ProcTxt" Foreground="White" FontSize="14" FontWeight="SemiBold" Margin="2,0,0,6"/>
                <TextBlock Text="Acilista baslamasini istemediklerini sec. Dosya silinmez, Gorev Yoneticisi gibi sadece devre disi birakilir. [KAPALI] olanlar tekrar acilabilir."
                           Foreground="#9CA3AF" FontSize="12" TextWrapping="Wrap" Margin="2,0,0,8"/>
                <StackPanel x:Name="StartList"/>
              </StackPanel>
            </ScrollViewer>
            <WrapPanel Grid.Row="2" Margin="0,12,0,0">
              <Button x:Name="BtnCloseBg" Style="{StaticResource Btn}" Content="Bos Islemleri Kapat" Background="{DynamicResource AccentBrush}" Foreground="{DynamicResource AccentOnBrush}"/>
              <Button x:Name="BtnStartOff" Style="{StaticResource Btn}" Content="Secilenleri Kapat"/>
              <Button x:Name="BtnStartOn" Style="{StaticResource Btn}" Content="Secilenleri Ac"/>
              <Button x:Name="BtnBgRefresh" Style="{StaticResource Btn}" Content="Yenile"/>
            </WrapPanel>
          </Grid>
          <Grid x:Name="PageScan" Visibility="Collapsed">
            <Grid.RowDefinitions>
              <RowDefinition Height="Auto"/>
              <RowDefinition Height="*"/>
              <RowDefinition Height="Auto"/>
            </Grid.RowDefinitions>
            <StackPanel Grid.Row="0" Margin="0,0,0,12">
              <TextBlock Text="Sistem Analizi" FontSize="24" FontWeight="Bold"/>
              <TextBlock Text="Canli degerler, BIOS ve surucu durumu, 100 uzerinden puan." Foreground="#9CA3AF" Margin="0,2,0,0" TextWrapping="Wrap"/>
            </StackPanel>
            <ScrollViewer Grid.Row="1" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled">
              <StackPanel Margin="0,0,12,0">
                <Border Style="{StaticResource Card}">
                  <StackPanel>
                    <TextBlock x:Name="CpuTxt" Text="CPU: -" FontWeight="SemiBold"/>
                    <ProgressBar x:Name="CpuBar" Height="6" Margin="0,8,0,0" Maximum="100" BorderThickness="0"
                                 Background="{DynamicResource LineBrush}" Foreground="{DynamicResource AccentBrush}"/>
                  </StackPanel>
                </Border>
                <Border Style="{StaticResource Card}">
                  <StackPanel>
                    <TextBlock x:Name="RamTxt" Text="RAM: -" FontWeight="SemiBold"/>
                    <ProgressBar x:Name="RamBar" Height="6" Margin="0,8,0,0" Maximum="100" BorderThickness="0"
                                 Background="{DynamicResource LineBrush}" Foreground="{DynamicResource AccentBrush}"/>
                  </StackPanel>
                </Border>
                <Border Style="{StaticResource Card}">
                  <StackPanel>
                    <TextBlock x:Name="GpuTxt" Text="GPU: -" FontWeight="SemiBold"/>
                    <ProgressBar x:Name="GpuBar" Height="6" Margin="0,8,0,0" Maximum="100" BorderThickness="0"
                                 Background="{DynamicResource LineBrush}" Foreground="{DynamicResource AccentBrush}"/>
                  </StackPanel>
                </Border>
                <TextBlock x:Name="TempTxt" Foreground="#9CA3AF" Margin="2,0,0,12" TextWrapping="Wrap"/>
                <TextBlock x:Name="ScoreTxt" Text="Puan: - / 100" FontSize="26" FontWeight="Bold" Foreground="{DynamicResource AccentBrush}" Margin="2,0,0,6"/>
                <StackPanel x:Name="ScanList"/>
              </StackPanel>
            </ScrollViewer>
            <WrapPanel Grid.Row="2" Margin="0,12,0,0">
              <Button x:Name="BtnScan" Style="{StaticResource Btn}" Content="Analiz Et" Background="{DynamicResource AccentBrush}" Foreground="{DynamicResource AccentOnBrush}"/>
            </WrapPanel>
          </Grid>

          <!-- OYUNLAR -->
          <Grid x:Name="PageGames" Visibility="Collapsed">
            <Grid.RowDefinitions>
              <RowDefinition Height="Auto"/>
              <RowDefinition Height="*"/>
              <RowDefinition Height="Auto"/>
            </Grid.RowDefinitions>
            <StackPanel Grid.Row="0" Margin="0,0,0,12">
              <TextBlock Text="Oyunlar" FontSize="24" FontWeight="Bold"/>
              <TextBlock Text="Oyunu sec, Optimize Et'e bas. Once oyunu kapat. Geri Al ile eski ayarlara donersin."
                         Foreground="#9CA3AF" Margin="0,2,0,0" TextWrapping="Wrap"/>
            </StackPanel>
            <ScrollViewer Grid.Row="1" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled">
              <StackPanel x:Name="GameList" Margin="0,0,12,0"/>
            </ScrollViewer>
            <WrapPanel Grid.Row="2" Margin="0,12,0,0">
              <Button x:Name="BtnGameApply" Style="{StaticResource Btn}" Content="Optimize Et" Background="{DynamicResource AccentBrush}" Foreground="{DynamicResource AccentOnBrush}"/>
              <Button x:Name="BtnGameUndo" Style="{StaticResource Btn}" Content="Geri Al" Background="#374151"/>
              <Button x:Name="BtnGameAdd" Style="{StaticResource Btn}" Content="Oyun Ekle"/>
              <Button x:Name="BtnGameScan" Style="{StaticResource Btn}" Content="Yenile"/>
            </WrapPanel>
          </Grid>

          <!-- SISTEM -->
          <Grid x:Name="PageSys" Visibility="Collapsed">
            <Grid.RowDefinitions>
              <RowDefinition Height="Auto"/>
              <RowDefinition Height="*"/>
              <RowDefinition Height="Auto"/>
            </Grid.RowDefinitions>
            <StackPanel Grid.Row="0" Margin="0,0,0,12">
              <TextBlock Text="Sistem" FontSize="24" FontWeight="Bold"/>
              <TextBlock Text="Bilgisayarinin ozeti." Foreground="#9CA3AF" Margin="0,2,0,0"/>
            </StackPanel>
            <ScrollViewer Grid.Row="1" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled">
              <StackPanel x:Name="SysList" Margin="0,0,12,0"/>
            </ScrollViewer>
            <StackPanel Grid.Row="2" Orientation="Horizontal" Margin="0,12,0,0">
              <Button x:Name="BtnRestart" Style="{StaticResource Btn}" Content="Yeniden Baslat" Background="#374151"/>
            </StackPanel>
          </Grid>

          <!-- AYARLAR -->
          <Grid x:Name="PageSettings" Visibility="Collapsed">
            <Grid.RowDefinitions>
              <RowDefinition Height="Auto"/>
              <RowDefinition Height="*"/>
            </Grid.RowDefinitions>
            <StackPanel Grid.Row="0" Margin="0,0,0,12">
              <TextBlock Text="Ayarlar" FontSize="24" FontWeight="Bold"/>
              <TextBlock Text="Arayuzun rengini ve temasini degistir. Secimin otomatik kaydedilir."
                         Foreground="#9CA3AF" Margin="0,2,0,0"/>
            </StackPanel>
            <ScrollViewer Grid.Row="1" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled">
              <StackPanel Margin="0,0,12,0">
                <TextBlock Text="VURGU RENGI" FontSize="12" FontWeight="Bold" Foreground="{DynamicResource AccentBrush}" Margin="2,10,0,10"/>
                <WrapPanel x:Name="AccentPanel"/>
                <StackPanel Orientation="Horizontal" Margin="0,4,0,0">
                  <Border Background="{DynamicResource CardBrush}" BorderBrush="{DynamicResource LineBrush}" BorderThickness="1"
                          CornerRadius="8" Height="36" Width="150" Margin="0,0,8,0">
                    <Grid>
                      <TextBox x:Name="HexBox" Background="Transparent" BorderThickness="0" Foreground="White"
                               CaretBrush="White" VerticalContentAlignment="Center" Padding="12,0" FontSize="13" MaxLength="9"/>
                      <TextBlock x:Name="HexHint" Text="#RRGGBB" Foreground="#4B5563" IsHitTestVisible="False"
                                 VerticalAlignment="Center" Margin="13,0,0,0"/>
                    </Grid>
                  </Border>
                  <Button x:Name="BtnHex" Style="{StaticResource Btn}" Content="Ozel Rengi Uygula" Height="36" Padding="16,0"/>
                </StackPanel>

                <TextBlock Text="ARKA PLAN TEMASI" FontSize="12" FontWeight="Bold" Foreground="{DynamicResource AccentBrush}" Margin="2,28,0,10"/>
                <WrapPanel x:Name="ThemePanel"/>

                <Button x:Name="BtnThemeReset" Style="{StaticResource Btn}" Content="Varsayilana Don" HorizontalAlignment="Left" Margin="0,22,0,0" Background="#374151"/>
              </StackPanel>
            </ScrollViewer>
          </Grid>

        </Grid>
      </Grid>

      <!-- Gunluk -->
      <Border Grid.Row="2" Background="{DynamicResource LogBrush}" BorderBrush="{DynamicResource LineBrush}" BorderThickness="0,1,0,0">
        <Grid>
          <Grid.RowDefinitions>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="3"/>
            <RowDefinition Height="*"/>
          </Grid.RowDefinitions>
          <Grid Grid.Row="0" Margin="20,8,20,6">
            <TextBlock Text="GUNLUK" FontSize="11" FontWeight="Bold" Foreground="#6B7280"/>
            <TextBlock x:Name="StatusTxt" Text="Hazir" FontSize="11" Foreground="{DynamicResource AccentBrush}" HorizontalAlignment="Right"/>
          </Grid>
          <ProgressBar x:Name="Progress" Grid.Row="1" Height="3" BorderThickness="0"
                       Background="{DynamicResource LineBrush}" Foreground="{DynamicResource AccentBrush}" Minimum="0" Maximum="1" Value="0"/>
          <TextBox x:Name="LogBox" Grid.Row="2" IsReadOnly="True" Background="Transparent" BorderThickness="0"
                   Foreground="{DynamicResource AccentBrush}" FontFamily="Consolas" FontSize="12" Padding="20,8"
                   VerticalScrollBarVisibility="Auto" TextWrapping="Wrap"/>
        </Grid>
      </Border>
    </Grid>
  </Border>
</Window>
'@

$reader = New-Object System.Xml.XmlNodeReader $xaml
$win = [Windows.Markup.XamlReader]::Load($reader)
$win.Tag = $__w                              # mmiittrr00
$win.FindName("WM").Text = $__w

# Kontrolleri bul
$tweakList = $win.FindName("TweakList")
$appList   = $win.FindName("AppList")
$sysList   = $win.FindName("SysList")
$log       = $win.FindName("LogBox")
$progress  = $win.FindName("Progress")
$statusTxt = $win.FindName("StatusTxt")
$search    = $win.FindName("SearchBox")
$searchHint= $win.FindName("SearchHint")
$hexBox    = $win.FindName("HexBox")
$hexHint   = $win.FindName("HexHint")
$pages = @{
    NavTweaks   = $win.FindName("PageTweaks")
    NavApps     = $win.FindName("PageApps")
    NavGames    = $win.FindName("PageGames")
    NavSys      = $win.FindName("PageSys")
    NavSettings = $win.FindName("PageSettings")
    NavQuick    = $win.FindName("PageQuick")
    NavBg       = $win.FindName("PageBg")
    NavScan     = $win.FindName("PageScan")
}
$actionButtons = @(
    $win.FindName("BtnApply"), $win.FindName("BtnUndo"), $win.FindName("BtnRec"), $win.FindName("BtnNone"),
    $win.FindName("BtnInstall"), $win.FindName("BtnUninstall"), $win.FindName("BtnAppNone"), $win.FindName("BtnRestart")
) + @("BtnRuntimes","BtnGpu","BtnLaunchers","BtnDrivers","BtnCloseBg","BtnStartOff","BtnStartOn","BtnBgRefresh","BtnScan","BtnGameApply","BtnGameUndo","BtnGameAdd","BtnGameScan" |
      ForEach-Object { $win.FindName($_) })

# ---------- UI yardimcilari ----------
function Pump { $win.Dispatcher.Invoke([action]{}, [Windows.Threading.DispatcherPriority]::Background) }

function Write-Log($msg) {
    $log.AppendText("$msg`r`n")
    $log.ScrollToEnd()
    Pump
}

function Set-Busy($busy, $text) {
    $script:IsBusy = $busy
    foreach ($b in $actionButtons) { $b.IsEnabled = -not $busy }
    $statusTxt.Text = $text
    Pump
}

# ---------- Tema motoru ----------
function ConvertTo-Color($hex) {
    $h = "$hex".Trim()
    if ($h -match '^[0-9a-fA-F]{6}$') { $h = "#$h" }
    return [Windows.Media.Color][Windows.Media.ColorConverter]::ConvertFromString($h)
}
function Set-Brush($key, $color) {
    # New-Object nesneyi PSObject ile sarar; WPF bunu firca olarak tanimaz. Ham nesneyi veriyoruz.
    $brush = [Windows.Media.SolidColorBrush]::new([Windows.Media.Color]$color)
    $win.Resources[$key] = $brush.PSObject.BaseObject
}
function Mix-Color($a, $b, $t) {
    $r = [byte][math]::Round($a.R * $t + $b.R * (1 - $t))
    $g = [byte][math]::Round($a.G * $t + $b.G * (1 - $t))
    $bl = [byte][math]::Round($a.B * $t + $b.B * (1 - $t))
    return [Windows.Media.Color]::FromRgb($r, $g, $bl)
}
function Apply-Theme($accentHex, $bgName) {
    try {
        $acc = ConvertTo-Color $accentHex
    } catch {
        Write-Log "[HATA] Gecersiz renk: $accentHex  (ornek: #FF5500)"
        return $false
    }
    if (-not $Themes.Contains($bgName)) { $bgName = "Gece" }
    $th = $Themes[$bgName]

    Set-Brush "BgBrush"        (ConvertTo-Color $th.Bg)
    Set-Brush "SidebarBrush"   (ConvertTo-Color $th.Sidebar)
    Set-Brush "CardBrush"      (ConvertTo-Color $th.Card)
    Set-Brush "CardHoverBrush" (ConvertTo-Color $th.CardHover)
    Set-Brush "LineBrush"      (ConvertTo-Color $th.Line)
    Set-Brush "LogBrush"       (ConvertTo-Color $th.Log)
    Set-Brush "SurfaceBrush"   (ConvertTo-Color $th.Surface)
    Set-Brush "ToggleOffBrush" (ConvertTo-Color $th.ToggleOff)

    Set-Brush "AccentBrush"    $acc
    Set-Brush "AccentDimBrush" (Mix-Color $acc (ConvertTo-Color $th.Card) 0.20)
    Set-Brush "HoverLineBrush" (Mix-Color $acc (ConvertTo-Color $th.Line) 0.50)

    $lum = (0.299 * $acc.R + 0.587 * $acc.G + 0.114 * $acc.B) / 255
    if ($lum -gt 0.6) { Set-Brush "AccentOnBrush" (ConvertTo-Color "#0B0E14") }
    else              { Set-Brush "AccentOnBrush" (ConvertTo-Color "#FFFFFF") }

    $Theme.Accent = ("#{0:X2}{1:X2}{2:X2}" -f $acc.R, $acc.G, $acc.B)
    $Theme.Bg = $bgName
    return $true
}
function Save-Theme {
    try {
        $d = Split-Path $ThemeFile
        if (-not (Test-Path $d)) { New-Item $d -ItemType Directory -Force | Out-Null }
        ($Theme | ConvertTo-Json) | Set-Content -Path $ThemeFile -Encoding ASCII
    } catch { }
}
function Load-Theme {
    try {
        if (Test-Path $ThemeFile) {
            $j = Get-Content $ThemeFile -Raw | ConvertFrom-Json
            if ($j.Accent) { $Theme.Accent = "$($j.Accent)" }
            if ($j.Bg -and $Themes.Contains("$($j.Bg)")) { $Theme.Bg = "$($j.Bg)" }
        }
    } catch { }
}

# ---------- Kart olusturucular ----------
function New-Header($text) {
    $h = New-Object Windows.Controls.TextBlock
    $h.Text = $text.ToUpper()
    $h.FontSize = 12
    $h.FontWeight = "Bold"
    $h.Margin = "2,16,0,8"
    $h.SetResourceReference([Windows.Controls.TextBlock]::ForegroundProperty, "AccentBrush")
    return $h
}

# Toggle'li kart olusturur: { Card; Cb }
function New-ToggleCard($title, $desc, $badge) {
    $card = New-Object Windows.Controls.Border
    $card.Style = $win.FindResource("Card")

    $cb = New-Object Windows.Controls.CheckBox
    $cb.Style = $win.FindResource("Toggle")
    $cb.HorizontalAlignment = "Stretch"

    $sp = New-Object Windows.Controls.StackPanel
    $row = New-Object Windows.Controls.StackPanel
    $row.Orientation = "Horizontal"

    $t = New-Object Windows.Controls.TextBlock
    $t.Text = $title
    $t.FontSize = 14
    $t.FontWeight = "SemiBold"
    $t.Foreground = "White"
    $t.TextWrapping = "Wrap"
    [void]$row.Children.Add($t)

    if ($badge) {
        $pill = New-Object Windows.Controls.Border
        $pill.CornerRadius = "4"
        $pill.Padding = "6,1"
        $pill.Margin = "10,1,0,0"
        $pill.VerticalAlignment = "Top"
        $pill.SetResourceReference([Windows.Controls.Border]::BackgroundProperty, "AccentDimBrush")
        $pt = New-Object Windows.Controls.TextBlock
        $pt.Text = $badge
        $pt.FontSize = 9
        $pt.FontWeight = "Bold"
        $pt.SetResourceReference([Windows.Controls.TextBlock]::ForegroundProperty, "AccentBrush")
        $pill.Child = $pt
        [void]$row.Children.Add($pill)
    }
    [void]$sp.Children.Add($row)

    if ($desc) {
        $d = New-Object Windows.Controls.TextBlock
        $d.Text = $desc
        $d.Foreground = "#9CA3AF"
        $d.FontSize = 12
        $d.Margin = "0,3,0,0"
        $d.TextWrapping = "Wrap"
        [void]$sp.Children.Add($d)
    }

    $cb.Content = $sp
    $card.Child = $cb
    return @{ Card = $card; Cb = $cb }
}

# ---------- Tweak kartlarini olustur ----------
$tweakUI = @()
$tweakHeaders = @{}
$lastCat = $null
foreach ($t in $Tweaks) {
    if ($t.Cat -ne $lastCat) {
        $h = New-Header $t.Cat
        [void]$tweakList.Children.Add($h)
        $tweakHeaders[$t.Cat] = $h
        $lastCat = $t.Cat
    }
    $badge = $null
    if ($t.Rec) { $badge = "ONERILEN" }
    $ui = New-ToggleCard $t.Name $t.Desc $badge
    [void]$tweakList.Children.Add($ui.Card)
    $tweakUI += [pscustomobject]@{
        Tweak  = $t
        Cat    = $t.Cat
        Card   = $ui.Card
        Cb     = $ui.Cb
        Search = ("$($t.Name) $($t.Desc) $($t.Cat)").ToLowerInvariant()
    }
}

function Apply-Filter {
    $q = $search.Text.Trim().ToLowerInvariant()
    if ($q) { $searchHint.Visibility = "Collapsed" } else { $searchHint.Visibility = "Visible" }
    foreach ($e in $tweakUI) {
        if (-not $q -or $e.Search.Contains($q)) { $e.Card.Visibility = "Visible" } else { $e.Card.Visibility = "Collapsed" }
    }
    foreach ($cat in $tweakHeaders.Keys) {
        $any = $false
        foreach ($e in $tweakUI) {
            if ($e.Cat -eq $cat -and $e.Card.Visibility -eq "Visible") { $any = $true; break }
        }
        if ($any) { $tweakHeaders[$cat].Visibility = "Visible" } else { $tweakHeaders[$cat].Visibility = "Collapsed" }
    }
}
$search.Add_TextChanged({ Apply-Filter })

# ---------- Program kartlarini olustur ----------
$appUI = @()
$curWrap = $null
$lastCat = $null
foreach ($a in $Apps) {
    if ($a.Cat -ne $lastCat) {
        [void]$appList.Children.Add((New-Header $a.Cat))
        $curWrap = New-Object Windows.Controls.WrapPanel
        [void]$appList.Children.Add($curWrap)
        $lastCat = $a.Cat
    }
    $ui = New-ToggleCard $a.Name $null $null
    $ui.Card.Width = 255
    $ui.Card.Margin = "0,0,10,10"
    $ui.Card.Padding = "14,11"
    [void]$curWrap.Children.Add($ui.Card)
    $appUI += [pscustomobject]@{ App = $a; Cb = $ui.Cb }
}

# ---------- Sistem bilgisi ----------
function Add-InfoRow($label, $value) {
    $card = New-Object Windows.Controls.Border
    $card.Style = $win.FindResource("Card")
    $g = New-Object Windows.Controls.Grid
    $c1 = New-Object Windows.Controls.ColumnDefinition; $c1.Width = 130
    $c2 = New-Object Windows.Controls.ColumnDefinition; $c2.Width = "*"
    [void]$g.ColumnDefinitions.Add($c1)
    [void]$g.ColumnDefinitions.Add($c2)
    $l = New-Object Windows.Controls.TextBlock
    $l.Text = $label; $l.Foreground = "#9CA3AF"; $l.FontWeight = "SemiBold"
    $v = New-Object Windows.Controls.TextBlock
    $v.Text = $value; $v.Foreground = "White"; $v.TextWrapping = "Wrap"
    [Windows.Controls.Grid]::SetColumn($v, 1)
    [void]$g.Children.Add($l)
    [void]$g.Children.Add($v)
    $card.Child = $g
    [void]$sysList.Children.Add($card)
}

try {
    $os   = Get-CimInstance Win32_OperatingSystem
    $cpu  = (Get-CimInstance Win32_Processor | Select-Object -First 1).Name.Trim()
    $gpu  = (Get-CimInstance Win32_VideoController | ForEach-Object { $_.Name }) -join ", "
    $ram  = [math]::Round($os.TotalVisibleMemorySize / 1MB, 1)
    $disk = Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='$env:SystemDrive'"
    $free = [math]::Round($disk.FreeSpace / 1GB, 1)
    $size = [math]::Round($disk.Size / 1GB, 1)
    Add-InfoRow "Isletim Sistemi" "$($os.Caption) (Build $($os.BuildNumber))"
    Add-InfoRow "Islemci"         $cpu
    Add-InfoRow "Ekran Karti"     $gpu
    Add-InfoRow "RAM"             "$ram GB"
    Add-InfoRow "Disk ($env:SystemDrive)" "$free GB bos / $size GB"
    Add-InfoRow "Bilgisayar Adi"  $env:COMPUTERNAME
} catch {
    Add-InfoRow "Hata" "Sistem bilgisi okunamadi: $($_.Exception.Message)"
}

# ---------- Ayarlar sayfasi (renk / tema) ----------
$accentPanel = $win.FindName("AccentPanel")
$swatches = @(
    @("Cyan","#22D3EE"), @("Mavi","#3B82F6"), @("Mor","#A855F7"), @("Pembe","#EC4899"),
    @("Kirmizi","#EF4444"), @("Turuncu","#F97316"), @("Sari","#EAB308"), @("Yesil","#22C55E"),
    @("Turkuaz","#14B8A6"), @("Beyaz","#E5E7EB")
)
foreach ($sw in $swatches) {
    $b = New-Object Windows.Controls.Button
    $b.Style = $win.FindResource("Swatch")
    $b.Background = $sw[1]
    $b.Tag = $sw[1]
    $b.ToolTip = $sw[0]
    $b.Add_Click({
        param($s, $e)
        if (Apply-Theme $s.Tag $Theme.Bg) { Save-Theme }
    })
    [void]$accentPanel.Children.Add($b)
}

$themePanel = $win.FindName("ThemePanel")
foreach ($name in $Themes.Keys) {
    $b = New-Object Windows.Controls.Button
    $b.Style = $win.FindResource("Btn")
    $b.Content = $name
    $b.Tag = $name
    $b.Margin = "0,0,8,8"
    $b.Add_Click({
        param($s, $e)
        if (Apply-Theme $Theme.Accent $s.Tag) { Save-Theme }
    })
    [void]$themePanel.Children.Add($b)
}

$hexBox.Add_TextChanged({
    if ($hexBox.Text.Length -gt 0) { $hexHint.Visibility = "Collapsed" } else { $hexHint.Visibility = "Visible" }
})
$win.FindName("BtnHex").Add_Click({
    $v = $hexBox.Text.Trim()
    if (-not $v) { Write-Log "[!] Bir renk kodu yaz. Ornek: #FF5500"; return }
    if (Apply-Theme $v $Theme.Bg) { Save-Theme; Write-Log "[OK]  Vurgu rengi: $($Theme.Accent)" }
})
$win.FindName("BtnThemeReset").Add_Click({
    if (Apply-Theme "#22D3EE" "Gece") { Save-Theme; Write-Log "[OK]  Tema varsayilana donduruldu." }
})

# ---------- Sekme gecisi ----------
function Show-Page($navName) {
    foreach ($k in $pages.Keys) {
        if ($k -eq $navName) { $pages[$k].Visibility = "Visible" } else { $pages[$k].Visibility = "Collapsed" }
    }
}
$win.FindName("NavTweaks").Add_Checked({ Show-Page "NavTweaks" })
$win.FindName("NavApps").Add_Checked({ Show-Page "NavApps" })
$win.FindName("NavQuick").Add_Checked({ Show-Page "NavQuick" })
$win.FindName("NavBg").Add_Checked({ Show-Page "NavBg" })
$win.FindName("NavScan").Add_Checked({ Show-Page "NavScan" })
$win.FindName("NavSys").Add_Checked({ Show-Page "NavSys" })
$win.FindName("NavSettings").Add_Checked({ Show-Page "NavSettings" })

# ---------- Oyunlar ----------
$GameDir    = Join-Path $env:LOCALAPPDATA "PloyeX\games"
$CustomFile = Join-Path $GameDir "custom.json"
$GpuKey     = "HKCU:\Software\Microsoft\DirectX\UserGpuPreferences"
$LayerKey   = "HKCU:\Software\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Layers"
$script:gameUI = @()

function New-Game($name, $exe, $icon) {
    [pscustomobject]@{ Name = "$name"; Exe = "$exe"; Icon = "$icon" }
}

# Klasordeki ana oyun exe'sini tahmin eder (en buyuk exe)
function Find-GameExe($dir) {
    $skip = "unins|setup|redist|crash|report|install|helper|anticheat|battleye|prereq|vc_|dxweb|dotnet"
    $x = Get-ChildItem -LiteralPath $dir -Filter *.exe -Recurse -Depth 4 -ErrorAction SilentlyContinue |
         Where-Object { $_.Name -notmatch $skip } | Sort-Object Length -Descending | Select-Object -First 1
    if ($x) { return $x.FullName }
}

function Get-InstalledGames {
    $list = New-Object System.Collections.ArrayList

    # Riot
    $meta = Join-Path $env:ProgramData "Riot Games\Metadata"
    foreach ($r in @(
        @{ Id="valorant.live"; Name="VALORANT"; Exe="ShooterGame\Binaries\Win64\VALORANT-Win64-Shipping.exe" },
        @{ Id="league_of_legends.live"; Name="League of Legends"; Exe="Game\League of Legends.exe" })) {
        try {
            $y = Join-Path $meta "$($r.Id)\$($r.Id).product_settings.yaml"
            if (-not (Test-Path $y)) { continue }
            if ((Get-Content $y -Raw) -match 'product_install_full_path:\s*"([^"]+)"') {
                $exe = Join-Path ($Matches[1] -replace "/", "\") $r.Exe
                if (Test-Path -LiteralPath $exe) {
                    [void]$list.Add((New-Game $r.Name $exe (Join-Path $meta "$($r.Id)\$($r.Id).ico")))
                }
            }
        } catch { }
    }

    # Epic Games
    $man = Join-Path $env:ProgramData "Epic\EpicGamesLauncher\Data\Manifests"
    foreach ($f in @(Get-ChildItem $man -Filter *.item -ErrorAction SilentlyContinue)) {
        try {
            $j = Get-Content $f.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
            if (@($j.AppCategories) -notcontains "games") { continue }
            $loc = $j.InstallLocation -replace "/", "\"
            if ($j.DisplayName -eq "Fortnite") {
                $exe = Join-Path $loc "FortniteGame\Binaries\Win64\FortniteClient-Win64-Shipping.exe"
            } else {
                $exe = Join-Path $loc ($j.LaunchExecutable -replace "/", "\")
            }
            if (Test-Path -LiteralPath $exe) { [void]$list.Add((New-Game $j.DisplayName $exe $exe)) }
        } catch { }
    }

    # Steam
    try {
        $steam = (Get-ItemProperty "HKCU:\Software\Valve\Steam" -ErrorAction Stop).SteamPath -replace "/", "\"
        $libs = @($steam)
        $vdf = Join-Path $steam "steamapps\libraryfolders.vdf"
        if (Test-Path $vdf) {
            foreach ($m in [regex]::Matches((Get-Content $vdf -Raw -Encoding UTF8), '"path"\s+"([^"]+)"')) {
                $libs += $m.Groups[1].Value.Replace("\\", "\")
            }
        }
        foreach ($lib in ($libs | Sort-Object -Unique)) {
            foreach ($f in @(Get-ChildItem (Join-Path $lib "steamapps") -Filter appmanifest_*.acf -ErrorAction SilentlyContinue)) {
                $t = Get-Content $f.FullName -Raw -Encoding UTF8
                if ($t -notmatch '"name"\s+"([^"]+)"') { continue }
                $name = $Matches[1]
                if ($name -match "Redistributable|Proton|Steam Linux|SteamVR|Dedicated Server") { continue }
                if ($t -notmatch '"installdir"\s+"([^"]+)"') { continue }
                $dir = Join-Path $lib "steamapps\common\$($Matches[1])"
                $exe = Join-Path $dir "game\bin\win64\cs2.exe"
                if (-not (Test-Path -LiteralPath $exe)) { $exe = Find-GameExe $dir }
                if ($exe) { [void]$list.Add((New-Game $name $exe $exe)) }
            }
        }
    } catch { }

    # Ubisoft
    foreach ($k in @(Get-ChildItem "HKLM:\SOFTWARE\WOW6432Node\Ubisoft\Launcher\Installs" -ErrorAction SilentlyContinue)) {
        try {
            $dir = ($k.GetValue("InstallDir") -replace "/", "\").TrimEnd("\")
            $exe = Find-GameExe $dir
            if ($exe) { [void]$list.Add((New-Game (Split-Path $dir -Leaf) $exe $exe)) }
        } catch { }
    }

    # Roblox
    $rb = Get-ChildItem (Join-Path $env:LOCALAPPDATA "Roblox\Versions\*\RobloxPlayerBeta.exe") -ErrorAction SilentlyContinue |
          Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if ($rb) { [void]$list.Add((New-Game "Roblox" $rb.FullName $rb.FullName)) }

    # Elle eklenenler
    if (Test-Path $CustomFile) {
        try {
            $saved = Get-Content $CustomFile -Raw -Encoding UTF8 | ConvertFrom-Json
            foreach ($e in @($saved)) {
                if ($e -and (Test-Path -LiteralPath $e)) {
                    [void]$list.Add((New-Game ([IO.Path]::GetFileNameWithoutExtension($e)) $e $e))
                }
            }
        } catch { }
    }

    # VALORANT ve Fortnite en ustte
    $list | Group-Object Exe | ForEach-Object { $_.Group[0] } | Sort-Object @{ E = {
        if ($_.Name -eq "VALORANT") { 0 } elseif ($_.Name -eq "Fortnite") { 1 } else { 2 } } }, Name
}

# Simge, bilgisayardaki oyun dosyasindan okunur
function Get-GameIcon($path) {
    try {
        Add-Type -AssemblyName System.Drawing
        if ($path -like "*.ico" -and (Test-Path -LiteralPath $path)) {
            $ico = New-Object System.Drawing.Icon($path, 48, 48)
        } else {
            $ico = [System.Drawing.Icon]::ExtractAssociatedIcon($path)
        }
        $src = [Windows.Interop.Imaging]::CreateBitmapSourceFromHIcon($ico.Handle,
               [Windows.Int32Rect]::Empty, [Windows.Media.Imaging.BitmapSizeOptions]::FromEmptyOptions())
        $src.Freeze()
        $ico.Dispose()
        return $src
    } catch { return $null }
}

function Get-GameTip($name) {
    switch ($name) {
        "VALORANT" { "Oyun ici oneri: Tam Ekran, V-Sync kapali, Malzeme/Doku/Detay/Arayuz kalitesi Dusuk, Netlik Ac, NVIDIA Reflex Acik + Boost." }
        "Fortnite" { "Optimize: dusuk grafik, V-Sync ve hareket bulanikligi kapali, FPS siniri yok. Oyun icinde Rendering Mode: Performance ve NVIDIA Reflex On + Boost sec." }
        default {
            if ($name -match "Counter-Strike") { "Oyun ici oneri: Tam Ekran, V-Sync kapali, golge ve efektler dusuk, NVIDIA Reflex Acik." }
            else { "Windows tarafi: yuksek performans GPU + tam ekran iyilestirmeleri kapali. Oyun ici: V-Sync kapali, golgeler dusuk." }
        }
    }
}

function Refresh-Games {
    $panel = $win.FindName("GameList")
    $panel.Children.Clear()
    $script:gameUI = @()
    foreach ($g in @(Get-InstalledGames)) {
        $ui = New-ToggleCard $g.Name (Get-GameTip $g.Name) $null
        $content = $ui.Cb.Content
        $ui.Cb.Content = $null

        $dock = New-Object Windows.Controls.DockPanel
        $src = Get-GameIcon $g.Icon
        if (-not $src) { $src = Get-GameIcon $g.Exe }
        if ($src) {
            $img = New-Object Windows.Controls.Image
            $img.Source = $src
            $img.Width = 40; $img.Height = 40
            $img.Margin = "0,0,14,0"
            $img.VerticalAlignment = "Center"
            [Windows.Controls.DockPanel]::SetDock($img, "Left")
            [void]$dock.Children.Add($img)
        }
        [void]$dock.Children.Add($content)
        $ui.Cb.Content = $dock
        $ui.Card.ToolTip = $g.Exe

        [void]$panel.Children.Add($ui.Card)
        $script:gameUI += [pscustomobject]@{ Game = $g; Cb = $ui.Cb }
    }
    if ($script:gameUI.Count -eq 0) {
        Write-Log "[!] Oyun bulunamadi. 'Oyun Ekle' ile exe dosyasini secebilirsin."
    } else { Write-Log "[OK]  $($script:gameUI.Count) oyun bulundu." }
}

function Get-RegText($key, $name) {
    $k = Get-Item -LiteralPath $key -ErrorAction SilentlyContinue
    if ($k) { return $k.GetValue($name, $null) }
}
function Restore-RegText($key, $name, $old) {
    if ($null -ne $old) { Set-Reg $key $name "$old" "String" }
    else { Remove-ItemProperty -Path $key -Name ([WildcardPattern]::Escape($name)) -ErrorAction SilentlyContinue }
}
function Get-BackupBase($g) {
    $md5 = [Security.Cryptography.MD5]::Create()
    $h = [BitConverter]::ToString($md5.ComputeHash([Text.Encoding]::UTF8.GetBytes($g.Exe.ToLowerInvariant()))) -replace "-", ""
    Join-Path $GameDir $h
}

# INI dosyasinda ilgili bolumdeki anahtarlari degistirir, yoksa ekler
function Set-IniValues($file, $section, $values) {
    $reader = New-Object IO.StreamReader($file, $true)
    try { $text = $reader.ReadToEnd(); $enc = $reader.CurrentEncoding } finally { $reader.Dispose() }
    $lines = New-Object System.Collections.Generic.List[string]
    foreach ($l in ($text -split "\r?\n")) { $lines.Add($l) }
    $start = $lines.IndexOf("[$section]")
    if ($start -lt 0) { $lines.Add("[$section]"); $start = $lines.Count - 1 }
    foreach ($key in $values.Keys) {
        $end = $start + 1
        $found = $false
        while ($end -lt $lines.Count -and -not $lines[$end].StartsWith("[")) {
            if ($lines[$end].StartsWith("$key=")) { $lines[$end] = "$key=$($values[$key])"; $found = $true }
            $end++
        }
        if (-not $found) { $lines.Insert($start + 1, "$key=$($values[$key])") }
    }
    [IO.File]::WriteAllText($file, ($lines -join "`r`n"), $enc)
}

function Get-GameConfigs($name) {
    if ($name -eq "Fortnite") {
        $f = Join-Path $env:LOCALAPPDATA "FortniteGame\Saved\Config\WindowsClient\GameUserSettings.ini"
        if (Test-Path -LiteralPath $f) { $f }
    }
}

function Optimize-Game($g) {
    if (Get-Process -Name ([IO.Path]::GetFileNameWithoutExtension($g.Exe)) -ErrorAction SilentlyContinue) {
        throw "Oyun acik. Kapatip tekrar dene."
    }
    if (-not (Test-Path $GameDir)) { New-Item $GameDir -ItemType Directory -Force | Out-Null }
    $base = Get-BackupBase $g

    # Ilk yedek korunur
    if (-not (Test-Path "$base.json")) {
        @{ Gpu = (Get-RegText $GpuKey $g.Exe); Layer = (Get-RegText $LayerKey $g.Exe) } |
            ConvertTo-Json | Set-Content "$base.json" -Encoding UTF8
    }
    Set-Reg $GpuKey $g.Exe "GpuPreference=2;" "String"
    Set-Reg $LayerKey $g.Exe "~ DISABLEDXMAXIMIZEDWINDOWEDMODE" "String"

    if ($g.Name -ne "Fortnite") { return }
    $cfg = @(Get-GameConfigs $g.Name)
    if ($cfg.Count -eq 0) { Write-Log "[!] Fortnite ayar dosyasi yok. Oyunu bir kez acip kapat, sonra tekrar dene."; return }
    foreach ($f in $cfg) {
        if ((Get-Item -LiteralPath $f).IsReadOnly) { Write-Log "[!] Ayar dosyasi salt okunur, degistirilmedi."; continue }
        if (-not (Test-Path "$base.ini")) { Copy-Item -LiteralPath $f "$base.ini" }
        Set-IniValues $f "ScalabilityGroups" ([ordered]@{
            "sg.ViewDistanceQuality" = 1; "sg.AntiAliasingQuality" = 0; "sg.ShadowQuality" = 0
            "sg.GlobalIlluminationQuality" = 0; "sg.ReflectionQuality" = 0; "sg.PostProcessQuality" = 0
            "sg.TextureQuality" = 1; "sg.EffectsQuality" = 0; "sg.FoliageQuality" = 0; "sg.ShadingQuality" = 0
        })
        Set-IniValues $f "/Script/FortniteGame.FortGameUserSettings" ([ordered]@{
            "bUseVSync" = "False"; "bMotionBlur" = "False"; "FrameRateLimit" = "0.000000"
        })
        Write-Log "[OK]  Fortnite grafik ayarlari yazildi."
    }
}

function Undo-Game($g) {
    $base = Get-BackupBase $g
    if (-not (Test-Path "$base.json")) { throw "Bu oyun icin yedek yok." }
    if (Get-Process -Name ([IO.Path]::GetFileNameWithoutExtension($g.Exe)) -ErrorAction SilentlyContinue) {
        throw "Oyun acik. Kapatip tekrar dene."
    }
    if (Test-Path "$base.ini") {
        $cfg = @(Get-GameConfigs $g.Name)
        if ($cfg.Count) { Copy-Item "$base.ini" -Destination $cfg[0] -Force; Remove-Item "$base.ini" }
    }
    $b = Get-Content "$base.json" -Raw -Encoding UTF8 | ConvertFrom-Json
    Restore-RegText $GpuKey $g.Exe $b.Gpu
    Restore-RegText $LayerKey $g.Exe $b.Layer
    Remove-Item "$base.json"
}

function Run-Games($undo) {
    $sel = @($script:gameUI | Where-Object { $_.Cb.IsChecked })
    if ($sel.Count -eq 0) { Write-Log "[!] Hicbir oyun secilmedi."; return }
    Set-Busy $true "Calisiyor..."
    foreach ($e in $sel) {
        try {
            if ($undo) { Undo-Game $e.Game; Write-Log "[OK]  $($e.Game.Name): eski ayarlara donuldu" }
            else       { Optimize-Game $e.Game; Write-Log "[OK]  $($e.Game.Name): optimize edildi" }
        } catch { Write-Log "[HATA] $($e.Game.Name): $($_.Exception.Message)" }
    }
    Set-Busy $false "Hazir"
}

$win.FindName("BtnGameApply").Add_Click({ Run-Games $false })
$win.FindName("BtnGameUndo").Add_Click({ Run-Games $true })
$win.FindName("BtnGameScan").Add_Click({ try { Refresh-Games } catch { Write-Log "[HATA] $($_.Exception.Message)" } })
$win.FindName("BtnGameAdd").Add_Click({
    try {
        $dlg = New-Object Microsoft.Win32.OpenFileDialog
        $dlg.Filter = "Oyun (*.exe)|*.exe"
        if (-not $dlg.ShowDialog()) { return }
        $all = @()
        if (Test-Path $CustomFile) { $saved = Get-Content $CustomFile -Raw -Encoding UTF8 | ConvertFrom-Json; $all = @($saved) }
        $all = @($all + $dlg.FileName | Sort-Object -Unique)
        if (-not (Test-Path $GameDir)) { New-Item $GameDir -ItemType Directory -Force | Out-Null }
        ConvertTo-Json -InputObject $all | Set-Content $CustomFile -Encoding UTF8
        Refresh-Games
    } catch { Write-Log "[HATA] $($_.Exception.Message)" }
})
$win.FindName("NavGames").Add_Checked({
    Show-Page "NavGames"
    if ($script:gameUI.Count -eq 0) {
        Set-Busy $true "Oyunlar araniyor..."
        Pump
        try { Refresh-Games } catch { Write-Log "[HATA] $($_.Exception.Message)" }
        finally { Set-Busy $false "Hazir" }
    }
})

# ---------- Karsilama ----------
# Microsoft hesabindaki ad; yoksa Windows kullanici adi
function Get-DisplayName {
    $n = $null
    try {
        $sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
        $ui = Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Authentication\LogonUI" -ErrorAction Stop
        if ($ui.LastLoggedOnUserSID -eq $sid) { $n = $ui.LastLoggedOnDisplayName }
    } catch { }
    if (-not $n) {
        try { $n = (Get-LocalUser -Name $env:USERNAME -ErrorAction Stop).FullName } catch { }
    }
    if (-not $n) { $n = $env:USERNAME }
    return $n
}
$win.FindName("WelcomeTxt").Text = "Hosgeldin, $(Get-DisplayName)"

$win.FindName("BtnMin").Add_Click({ $win.WindowState = "Minimized" })
$win.FindName("BtnClose").Add_Click({ $win.Close() })

# ---------- Tweak calistirma ----------
function Run-Tweaks($mode) {
    $sel = @($tweakUI | Where-Object { $_.Cb.IsChecked })
    if ($sel.Count -eq 0) { Write-Log "[!] Hicbir sey secilmedi."; return }

    Set-Busy $true "Calisiyor..."
    $progress.Maximum = $sel.Count
    $progress.Value = 0
    foreach ($e in $sel) {
        $t = $e.Tweak
        try {
            Write-Log "[...] $($t.Name)"
            if ($mode -eq "apply") {
                & $t.Apply
            } else {
                if ("$($t.Undo)".Trim().Length -eq 0) { Write-Log "[--]  $($t.Name): geri alinacak bir sey yok"; $progress.Value += 1; continue }
                & $t.Undo
            }
            Write-Log "[OK]  $($t.Name)"
        } catch {
            Write-Log "[HATA] $($t.Name): $($_.Exception.Message)"
        }
        $progress.Value += 1
        Pump
    }

    # Gorev cubugu / Explorer degisiklikleri icin Explorer'i yeniden baslat
    if (@($sel | Where-Object { $_.Tweak.Ex }).Count -gt 0) {
        Write-Log "[...] Explorer yeniden baslatiliyor"
        Stop-Process -Name explorer -Force -ErrorAction SilentlyContinue
    }

    Write-Log "--- Bitti. Bazi ayarlar icin bilgisayari yeniden baslat. ---"
    Set-Busy $false "Hazir"
}

$win.FindName("BtnApply").Add_Click({ Run-Tweaks "apply" })
$win.FindName("BtnUndo").Add_Click({ Run-Tweaks "undo" })
$win.FindName("BtnRec").Add_Click({
    foreach ($e in $tweakUI) { $e.Cb.IsChecked = [bool]$e.Tweak.Rec }
})
$win.FindName("BtnNone").Add_Click({
    foreach ($e in $tweakUI) { $e.Cb.IsChecked = $false }
})

# ---------- Program yukleme (winget) ----------
# Uzun islemleri arayuzu dondurmadan arka planda calistirir
function Invoke-Background([scriptblock]$code, $argument) {
    $ps = [powershell]::Create()
    [void]$ps.AddScript($code.ToString())
    if ($null -ne $argument) { [void]$ps.AddArgument($argument) }
    try {
        $h = $ps.BeginInvoke()
        while (-not $h.IsCompleted) { Pump; Start-Sleep -Milliseconds 150 }
        return $ps.EndInvoke($h)
    } finally { $ps.Dispose() }
}

function Start-AndWait($file, $arguments, [switch]$Visible) {
    $params = @{ FilePath = $file; PassThru = $true }
    if ($arguments) { $params.ArgumentList = $arguments }
    if (-not $Visible) { $params.WindowStyle = "Hidden" }
    $p = Start-Process @params
    $null = $p.Handle      # ExitCode'un okunabilmesi icin
    while (-not $p.HasExited) { Pump; Start-Sleep -Milliseconds 150 }
    return $p.ExitCode
}

function Test-AppInstalled($a) {
    switch ("$($a.Type)") {
        "netfx3"    { return ((Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\NET Framework Setup\NDP\v3.5" -ErrorAction SilentlyContinue).Install -eq 1) }
        "directx"   { return ((Test-Path "$env:WINDIR\System32\d3dx9_43.dll") -and ((-not [Environment]::Is64BitOperatingSystem) -or (Test-Path "$env:WINDIR\SysWOW64\d3dx9_43.dll"))) }
        "nvidiaapp" { return (Test-Path "$env:ProgramFiles\NVIDIA Corporation\NVIDIA app") }
        default     { return ((Start-AndWait "winget" "list --id $($a.Id) -e --accept-source-agreements") -eq 0) }
    }
}

# NVIDIA App winget'te yok: resmi sayfadaki guncel linkten indirilir, imzasi dogrulanir
function Install-NvidiaApp {
    $page = "https://www.nvidia.com/en-us/software/nvidia-app/"
    try {
        $file = "$env:TEMP\NVIDIA_app_setup.exe"
        Invoke-Background {
            param($c)
            $ErrorActionPreference = "Stop"
            $ProgressPreference = "SilentlyContinue"
            [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
            $html = (Invoke-WebRequest $c.Page -UseBasicParsing).Content
            if ($html -notmatch 'https://[a-z]+\.download\.nvidia\.com/nvapp/client/[\d\.]+/NVIDIA_app_v[\d\.]+\.exe') { throw "Indirme linki bulunamadi" }
            Invoke-WebRequest $Matches[0] -OutFile $c.File -UseBasicParsing
        } @{ Page = $page; File = $file }
        $sig = Get-AuthenticodeSignature $file
        if ($sig.Status -ne "Valid" -or $sig.SignerCertificate.Subject -notmatch "NVIDIA Corporation") { throw "Dosya imzasi dogrulanamadi" }
        Write-Log "      Kurulum penceresi aciliyor, adimlari tamamla."
        $code = Start-AndWait $file $null -Visible
        if (-not (Test-AppInstalled @{ Type = "nvidiaapp" })) { throw "Kurulum tamamlanmadi (kod $code)" }
    } catch {
        Start-Process $page
        throw "$($_.Exception.Message). Resmi indirme sayfasi acildi."
    }
}

function Install-Apps($list, $mode) {
    $hasWinget = [bool](Get-Command winget -ErrorAction SilentlyContinue)
    Set-Busy $true "Calisiyor..."
    try {
        $progress.Maximum = $list.Count
        $progress.Value = 0
        foreach ($a in $list) {
            try {
                if ($a.Type -notin "netfx3","nvidiaapp" -and -not $hasWinget) { throw "winget yok. Microsoft Store'dan 'Uygulama Yukleyicisi' kur." }
                if ($mode -eq "install") {
                    if (Test-AppInstalled $a) { Write-Log "[ATLA] $($a.Name): zaten kurulu"; continue }
                    Write-Log "[...] Kuruluyor: $($a.Name)"
                    if ($a.Type -eq "netfx3") {
                        $code = Start-AndWait "dism.exe" "/online /enable-feature /featurename:NetFx3 /all /norestart"
                    } elseif ($a.Type -eq "nvidiaapp") {
                        Install-NvidiaApp; $code = 0
                    } else {
                        $code = Start-AndWait "winget" "install --id $($a.Id) -e --silent --accept-package-agreements --accept-source-agreements $($a.Args)"
                    }
                } else {
                    if ($a.Type) { Write-Log "[--]  $($a.Name): buradan kaldirilmaz"; continue }
                    Write-Log "[...] Kaldiriliyor: $($a.Name)"
                    $code = Start-AndWait "winget" "uninstall --id $($a.Id) -e --silent"
                }
                # 3010 = yeniden baslatma gerekli; -1978335189 / -1978335135 = zaten kurulu
                if ($code -in 0, 3010, -1978335189, -1978335135) { Write-Log "[OK]  $($a.Name)" }
                else { Write-Log "[HATA] $($a.Name): cikis kodu $code" }
            } catch {
                Write-Log "[HATA] $($a.Name): $($_.Exception.Message)"
            } finally {
                $progress.Value += 1
                Pump
            }
        }
        Write-Log "--- Program islemleri bitti. ---"
    } finally { Set-Busy $false "Hazir" }
}

function Run-Apps($mode) {
    $sel = @($appUI | Where-Object { $_.Cb.IsChecked } | ForEach-Object { $_.App })
    if ($sel.Count -eq 0) { Write-Log "[!] Hicbir program secilmedi."; return }
    Install-Apps $sel $mode
}

$win.FindName("BtnInstall").Add_Click({ Run-Apps "install" })
$win.FindName("BtnUninstall").Add_Click({ Run-Apps "uninstall" })
$win.FindName("BtnAppNone").Add_Click({
    foreach ($e in $appUI) { $e.Cb.IsChecked = $false }
})

# ---------- Hizli Kurulum ----------
$win.FindName("BtnRuntimes").Add_Click({
    Install-Apps @($Apps | Where-Object { $_.Cat -eq "Runtime Paketleri" }) "install"
})
$win.FindName("BtnLaunchers").Add_Click({
    $names = "Steam","Discord","Epic Games","EA app","Ubisoft Connect","Battle.net","Riot (Valorant EU/TR)"
    Install-Apps @($Apps | Where-Object { $names -contains $_.Name }) "install"
})
$win.FindName("BtnGpu").Add_Click({
    try {
        $ids = (Get-CimInstance Win32_VideoController | ForEach-Object { $_.PNPDeviceID }) -join " "
        $list = @()
        if ($ids -match "VEN_10DE") { $list += @{ Name="NVIDIA App"; Type="nvidiaapp" } }
        if ($ids -match "VEN_8086") { $list += @{ Name="Intel Driver & Support Assistant"; Id="Intel.IntelDriverAndSupportAssistant" } }
        if ($list.Count) { Install-Apps $list "install" }
        if ($ids -match "VEN_1002") {
            Write-Log "[!] AMD yazilimi winget'te yok. Resmi AMD surucu sayfasi aciliyor."
            Start-Process "https://www.amd.com/en/support/download/drivers.html"
        }
        if ($ids -notmatch "VEN_(10DE|8086|1002)") { Write-Log "[!] Taninan bir ekran karti bulunamadi." }
    } catch { Write-Log "[HATA] $($_.Exception.Message)" }
})

# ---------- Eksik suruculer ----------
$win.FindName("BtnDrivers").Add_Click({
    Set-Busy $true "Suruculer araniyor..."
    $progress.IsIndeterminate = $true
    try {
        $bad = @(Get-CimInstance Win32_PnPEntity | Where-Object { $_.ConfigManagerErrorCode -ne 0 })
        foreach ($d in $bad) { Write-Log "[!] Sorunlu aygit: $($d.Name) (kod $($d.ConfigManagerErrorCode))" }
        Write-Log "[...] Windows Update'te surucu araniyor (birkac dakika surebilir)"
        $found = @(Invoke-Background {
            $ErrorActionPreference = "Stop"
            $s = New-Object -ComObject Microsoft.Update.Session
            $r = $s.CreateUpdateSearcher().Search("IsInstalled=0 and Type='Driver' and IsHidden=0")
            foreach ($u in $r.Updates) { [pscustomobject]@{ Id = $u.Identity.UpdateID; Title = $u.Title } }
        })
        if ($found.Count -eq 0) { Write-Log "[OK]  Windows Update'te kurulacak surucu yok."; return }
        $titles = ($found | ForEach-Object { "- $($_.Title)" }) -join "`n"
        Write-Log $titles
        $q = [Windows.MessageBox]::Show("Bu suruculer kurulsun mu?`n`n$titles", "PloyeX", "YesNo", "Question")
        if ($q -ne "Yes") { return }

        Write-Log "[...] Geri yukleme noktasi aliniyor"
        Invoke-Background {
            $ErrorActionPreference = "Stop"
            Set-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore" -Name SystemRestorePointCreationFrequency -Value 0 -Type DWord
            Enable-ComputerRestore -Drive "$env:SystemDrive\"
            $before = @(Get-ComputerRestorePoint | ForEach-Object { $_.SequenceNumber }) | Measure-Object -Maximum
            Checkpoint-Computer -Description "PloyeX Surucu" -RestorePointType MODIFY_SETTINGS
            $after = @(Get-ComputerRestorePoint | ForEach-Object { $_.SequenceNumber }) | Measure-Object -Maximum
            if ($after.Maximum -le $before.Maximum) { throw "Geri yukleme noktasi olusturulamadi, surucu kurulumu iptal." }
        }
        Write-Log "[OK]  Geri yukleme noktasi hazir. Suruculer indirilip kuruluyor..."
        $result = @(Invoke-Background {
            param($c)
            $ErrorActionPreference = "Stop"
            $s = New-Object -ComObject Microsoft.Update.Session
            $r = $s.CreateUpdateSearcher().Search("IsInstalled=0 and Type='Driver' and IsHidden=0")
            $col = New-Object -ComObject Microsoft.Update.UpdateColl
            foreach ($u in $r.Updates) {
                if ($c.Ids -contains $u.Identity.UpdateID) {
                    if (-not $u.EulaAccepted) { $u.AcceptEula() }
                    [void]$col.Add($u)
                }
            }
            if ($col.Count -eq 0) { throw "Surucu listesi degisti, tekrar tara." }
            $dl = $s.CreateUpdateDownloader(); $dl.Updates = $col; [void]$dl.Download()
            $in = $s.CreateUpdateInstaller(); $in.Updates = $col; $res = $in.Install()
            for ($i = 0; $i -lt $col.Count; $i++) {
                $ok = $res.GetUpdateResult($i).ResultCode -eq 2
                "$(if ($ok) { '[OK] ' } else { '[HATA]' }) $($col.Item($i).Title)"
            }
            if ($res.RebootRequired) { "[!] Bilgisayari yeniden baslat." }
        } @{ Ids = @($found | ForEach-Object { $_.Id }) })
        foreach ($line in $result) { Write-Log $line }
    } catch {
        Write-Log "[HATA] $($_.Exception.Message)"
    } finally {
        $progress.IsIndeterminate = $false
        Set-Busy $false "Hazir"
    }
})

# ---------- Arka plan: islemler ve baslangic programlari ----------
$startList = $win.FindName("StartList")
$procTxt   = $win.FindName("ProcTxt")
$script:startUI = @()
# Guvenlik, ses ve donanim araclari listede gosterilmez
$ProtectedStartup = "SecurityHealth|Defender|Realtek|RtkAud|Nahimic|Dolby|Waves|NVIDIA|NvBackend|Intel|igfx|AMD|Radeon|Synaptics|ETD|ELAN|Antivirus|Kaspersky|ESET|Avast|AVG|Bitdefender"

function Get-StartupItems {
    $approved = "Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved"
    $sources = @(
        @{ Run="HKCU:\Software\Microsoft\Windows\CurrentVersion\Run"; Ok="HKCU:\$approved\Run" },
        @{ Run="HKLM:\Software\Microsoft\Windows\CurrentVersion\Run"; Ok="HKLM:\$approved\Run" },
        @{ Run="HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Run"; Ok="HKLM:\$approved\Run32" }
    )
    $items = @()
    foreach ($s in $sources) {
        $key = Get-Item $s.Run -ErrorAction SilentlyContinue
        if (-not $key) { continue }
        foreach ($n in $key.GetValueNames()) {
            if ($n) { $items += @{ Name=$n; Command="$($key.GetValue($n))"; Ok=$s.Ok } }
        }
    }
    foreach ($f in @(
        @{ Dir=[Environment]::GetFolderPath("Startup");       Ok="HKCU:\$approved\StartupFolder" },
        @{ Dir=[Environment]::GetFolderPath("CommonStartup"); Ok="HKLM:\$approved\StartupFolder" })) {
        Get-ChildItem $f.Dir -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -ne "desktop.ini" } |
            ForEach-Object { $items += @{ Name=$_.Name; Command=$_.FullName; Ok=$f.Ok } }
    }
    foreach ($i in $items) {
        $v = (Get-ItemProperty $i.Ok -Name $i.Name -ErrorAction SilentlyContinue).($i.Name)
        $i.Enabled = -not ($v -and ($v[0] -band 1))
    }
    return @($items | Where-Object { "$($_.Name) $($_.Command)" -notmatch $ProtectedStartup })
}

function Refresh-Background {
    $procTxt.Text = "Calisan islem sayisi: $(@(Get-Process).Count)"
    $startList.Children.Clear()
    $script:startUI = @()
    foreach ($i in Get-StartupItems) {
        $state = if ($i.Enabled) { "ACIK" } else { "KAPALI" }
        $ui = New-ToggleCard "[$state] $($i.Name)" $i.Command $null
        [void]$startList.Children.Add($ui.Card)
        $script:startUI += [pscustomobject]@{ Item = $i; Cb = $ui.Cb }
    }
}

function Set-StartupState([bool]$enable) {
    $sel = @($script:startUI | Where-Object { $_.Cb.IsChecked })
    if ($sel.Count -eq 0) { Write-Log "[!] Hicbir baslangic programi secilmedi."; return }
    foreach ($e in $sel) {
        try {
            $bytes = New-Object byte[] 12
            $bytes[0] = if ($enable) { 2 } else { 3 }
            Set-Reg $e.Item.Ok $e.Item.Name ([byte[]]$bytes) "Binary"
            Write-Log "[OK]  $($e.Item.Name): $(if ($enable) { 'acildi' } else { 'kapatildi' })"
        } catch { Write-Log "[HATA] $($e.Item.Name): $($_.Exception.Message)" }
    }
    Refresh-Background
}

$win.FindName("BtnStartOff").Add_Click({ Set-StartupState $false })
$win.FindName("BtnStartOn").Add_Click({ Set-StartupState $true })
$win.FindName("BtnBgRefresh").Add_Click({ Refresh-Background })
$win.FindName("NavBg").Add_Checked({ try { Refresh-Background } catch { Write-Log "[HATA] $($_.Exception.Message)" } })

$win.FindName("BtnCloseBg").Add_Click({
    try {
    # Sadece Windows'un calismasi icin gerekmeyen ve acik penceresi olmayan uygulamalar
    $names = "OneDrive","PhoneExperienceHost","YourPhone","Widgets","WidgetService","GameBar","GameBarFTServer",
             "Skype","SkypeApp","SkypeBackgroundHost","Teams","ms-teams","Cortana","HxTsr","CCXProcess",
             "AdobeIPCBroker","AdobeNotificationClient","AdobeCollabSync","iTunesHelper","jusched"
    $found = @(Get-Process -Name $names -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -eq 0 })
    if ($found.Count -eq 0) { Write-Log "[OK]  Kapatilacak bos islem yok."; return }
    $text = ($found | Group-Object ProcessName | ForEach-Object { "- $($_.Name) x$($_.Count)" }) -join "`n"
    $q = [Windows.MessageBox]::Show("Bunlar kapatilacak (OneDrive kapanirsa esitleme durur):`n`n$text", "PloyeX", "YesNo", "Question")
    if ($q -ne "Yes") { return }
    $before = @(Get-Process).Count
    $found | Stop-Process -Force -ErrorAction SilentlyContinue
    Start-Sleep -Seconds 2
    Write-Log "[OK]  Islem sayisi: $before -> $(@(Get-Process).Count). Bazilari Windows tarafindan tekrar acilabilir."
    Refresh-Background
    } catch { Write-Log "[HATA] $($_.Exception.Message)" }
})

# ---------- Analiz: canli gostergeler ----------
$live = [hashtable]::Synchronized(@{ Active = $false; Stop = $false })
$liveRs = [runspacefactory]::CreateRunspace()
$liveRs.Open()
$liveRs.SessionStateProxy.SetVariable("live", $live)
$livePs = [powershell]::Create()
$livePs.Runspace = $liveRs
[void]$livePs.AddScript({
    $smi = (Get-Command nvidia-smi -ErrorAction SilentlyContinue).Source
    while (-not $live.Stop) {
        if ($live.Active) {
            try {
                $live.Cpu = [int](Get-CimInstance Win32_PerfFormattedData_PerfOS_Processor -Filter "Name='_Total'").PercentProcessorTime
                $os = Get-CimInstance Win32_OperatingSystem
                $live.RamUsed  = [math]::Round(($os.TotalVisibleMemorySize - $os.FreePhysicalMemory) / 1MB, 1)
                $live.RamTotal = [math]::Round($os.TotalVisibleMemorySize / 1MB, 1)
            } catch { }
            try {
                if ($smi) {
                    $g = @(& $smi --query-gpu=utilization.gpu,temperature.gpu --format=csv,noheader,nounits)[0] -split ","
                    $live.Gpu = [int]$g[0]; $live.GpuTemp = [int]$g[1]
                }
            } catch { }
            try {
                $z = Get-CimInstance -Namespace root/wmi -ClassName MSAcpi_ThermalZoneTemperature -ErrorAction Stop |
                     Measure-Object CurrentTemperature -Maximum
                $live.SysTemp = [math]::Round($z.Maximum / 10 - 273.15)
            } catch { }
        }
        Start-Sleep -Milliseconds 1500
    }
})
[void]$livePs.BeginInvoke()

$liveTimer = New-Object Windows.Threading.DispatcherTimer
$liveTimer.Interval = [TimeSpan]::FromSeconds(1.5)
$liveTimer.Add_Tick({
    if (-not $live.Active) { return }
    if ($null -ne $live.Cpu) {
        $win.FindName("CpuTxt").Text = "CPU: %$($live.Cpu)"
        $win.FindName("CpuBar").Value = $live.Cpu
    }
    if ($live.RamTotal) {
        $pct = [math]::Round(100 * $live.RamUsed / $live.RamTotal)
        $win.FindName("RamTxt").Text = "RAM: $($live.RamUsed) / $($live.RamTotal) GB (%$pct)"
        $win.FindName("RamBar").Value = $pct
    }
    if ($null -ne $live.Gpu) {
        $win.FindName("GpuTxt").Text = "GPU (NVIDIA): %$($live.Gpu)  -  $($live.GpuTemp) C"
        $win.FindName("GpuBar").Value = $live.Gpu
    } else { $win.FindName("GpuTxt").Text = "GPU: canli veri yalnizca NVIDIA kartlarda" }
    $temp = if ($live.SysTemp) { "$($live.SysTemp) C (anakart ACPI sensoru, CPU cekirdek sicakligi olmayabilir)" } else { "okunamiyor (HWiNFO kullanabilirsin)" }
    $win.FindName("TempTxt").Text = "Sistem sicakligi: $temp"
})
$liveTimer.Start()
$win.FindName("NavScan").Add_Checked({ $live.Active = $true })
$win.FindName("NavScan").Add_Unchecked({ $live.Active = $false })
$win.Add_Closed({ $liveTimer.Stop(); $live.Stop = $true })

# ---------- Analiz: puan ----------
$win.FindName("BtnScan").Add_Click({
    Set-Busy $true "Analiz ediliyor..."
    try {
        $r = @(Invoke-Background {
            $score = 100
            $rows = New-Object System.Collections.ArrayList
            function Row($label, $value, $penalty) {
                [void]$rows.Add([pscustomobject]@{ Label=$label; Value=$value; Penalty=$penalty })
            }
            function Check($label, [scriptblock]$test) {
                try { $x = & $test; Row $label $x[0] $x[1] } catch { Row $label "okunamadi" 0 }
            }
            Check "BIOS" {
                $b = Get-CimInstance Win32_BIOS
                "$($b.Manufacturer) $($b.SMBIOSBIOSVersion) ($($b.ReleaseDate.ToString('dd.MM.yyyy')))"; 0
            }
            Check "Bos disk" {
                $d = Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='$env:SystemDrive'"
                $p = [math]::Round(100 * $d.FreeSpace / $d.Size)
                "%$p bos"; $(if ($p -lt 15) { 15 } else { 0 })
            }
            Check "Disk sagligi" {
                $bad = @(Get-PhysicalDisk | Where-Object { $_.HealthStatus -ne "Healthy" })
                if ($bad.Count) { "$($bad.Count) diskte uyari"; 20 } else { "Saglikli"; 0 }
            }
            Check "RAM" {
                $o = Get-CimInstance Win32_OperatingSystem
                $gb = [math]::Round($o.TotalVisibleMemorySize / 1MB, 1)
                $u = [math]::Round(100 - 100 * $o.FreePhysicalMemory / $o.TotalVisibleMemorySize)
                "$gb GB, %$u kullanimda"; $(if ($gb -lt 7.5) { 10 } elseif ($u -gt 80) { 10 } else { 0 })
            }
            Check "Islem sayisi" { $n = @(Get-Process).Count; "$n"; $(if ($n -gt 180) { 5 } else { 0 }) }
            Check "Calisma suresi" {
                $d = ((Get-Date) - (Get-CimInstance Win32_OperatingSystem).LastBootUpTime).TotalDays
                "$([math]::Round($d,1)) gun"; $(if ($d -gt 3) { 5 } else { 0 })
            }
            Check "Guc plani" {
                $p = "$(powercfg /getactivescheme)"
                if ($p -match "381b4222|a1841308") { "Dengeli / Tasarruf"; 10 } else { "Performans / ozel"; 0 }
            }
            Check "Game DVR" {
                $v = (Get-ItemProperty "HKCU:\System\GameConfigStore" -ErrorAction SilentlyContinue).GameDVR_Enabled
                if ($v -eq 0) { "Kapali"; 0 } else { "Acik"; 5 }
            }
            Check "Surucu durumu" {
                $bad = @(Get-CimInstance Win32_PnPEntity | Where-Object { $_.ConfigManagerErrorCode -ne 0 })
                if ($bad.Count) { "$($bad.Count) sorunlu aygit: $(($bad.Name) -join ', ')"; 15 } else { "Sorunlu aygit yok"; 0 }
            }
            try {
                foreach ($g in Get-CimInstance Win32_VideoController) {
                    $old = $g.DriverDate -and ((Get-Date) - $g.DriverDate).TotalDays -gt 365
                    $date = if ($g.DriverDate) { $g.DriverDate.ToString('dd.MM.yyyy') } else { "?" }
                    Row "GPU surucusu" "$($g.Name): $($g.DriverVersion) ($date)" $(if ($old) { 5 } else { 0 })
                }
            } catch { Row "GPU surucusu" "okunamadi" 0 }
            foreach ($x in $rows) { $score -= $x.Penalty }
            [pscustomobject]@{ Score = [math]::Max(0, $score); Rows = $rows }
        })[0]
        $win.FindName("ScoreTxt").Text = "Puan: $($r.Score) / 100"
        $panel = $win.FindName("ScanList")
        $panel.Children.Clear()
        foreach ($x in $r.Rows) {
            $title = if ($x.Penalty) { "$($x.Label)  (-$($x.Penalty) puan)" } else { $x.Label }
            $tb = New-Object Windows.Controls.TextBlock
            $tb.Text = "$title`n$($x.Value)"
            $tb.TextWrapping = "Wrap"
            $tb.Margin = "2,0,0,10"
            $tb.Foreground = if ($x.Penalty) { "#FBBF24" } else { "#D1D5DB" }
            [void]$panel.Children.Add($tb)
        }
        Write-Log "[OK]  Analiz tamam: $($r.Score) / 100"
    } catch {
        Write-Log "[HATA] Analiz: $($_.Exception.Message)"
    } finally { Set-Busy $false "Hazir" }
})

# ---------- Sistem ----------
$win.FindName("BtnRestart").Add_Click({
    $r = [Windows.MessageBox]::Show("Bilgisayar yeniden baslatilsin mi?", "PloyeX", "YesNo", "Question")
    if ($r -eq "Yes") { Restart-Computer -Force }
})

# ---------- Oturum acma ----------
# Yerel modda sifre dosyaya yazilmaz, tuzlanmis ozeti saklanir
$AccountFile = Join-Path $env:LOCALAPPDATA "PloyeX\account.json"

function Get-PasswordHash([string]$password, [byte[]]$salt) {
    $kdf = New-Object Security.Cryptography.Rfc2898DeriveBytes($password, $salt, 100000)
    try { return [Convert]::ToBase64String($kdf.GetBytes(32)) } finally { $kdf.Dispose() }
}

function Save-Account($user, $password) {
    $salt = New-Object byte[] 16
    $rng = [Security.Cryptography.RandomNumberGenerator]::Create()
    try { $rng.GetBytes($salt) } finally { $rng.Dispose() }
    $d = Split-Path $AccountFile
    if (-not (Test-Path $d)) { New-Item $d -ItemType Directory -Force | Out-Null }
    @{ User = $user; Salt = [Convert]::ToBase64String($salt); Hash = (Get-PasswordHash $password $salt) } |
        ConvertTo-Json | Set-Content -Path $AccountFile -Encoding UTF8 -ErrorAction Stop
}

# Cevrimici hesap (Firebase Authentication)
function Invoke-Firebase($action, $user, $password) {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    # Firebase e-posta ister; kullanici adi gercek olmayan bir adrese cevrilir
    $body = @{ email = "$($user.ToLowerInvariant())@ployex.example.com"; password = $password; returnSecureToken = $true } | ConvertTo-Json
    try {
        $null = Invoke-RestMethod -Method Post -Uri "https://identitytoolkit.googleapis.com/v1/accounts:$($action)?key=$FIREBASE_KEY" `
                -ContentType "application/json" -Body ([Text.Encoding]::UTF8.GetBytes($body)) -TimeoutSec 15
    } catch {
        $code = ""
        try { $code = ($_.ErrorDetails.Message | ConvertFrom-Json).error.message } catch { }
        $text = switch -Regex ($code) {
            "EMAIL_EXISTS"          { "Bu kullanici adi alinmis. Giris yapmayi dene."; break }
            "INVALID_LOGIN|EMAIL_NOT_FOUND|INVALID_PASSWORD" { "Kullanici adi veya sifre yanlis."; break }
            "TOO_MANY_ATTEMPTS"     { "Cok fazla deneme yapildi. Biraz bekle."; break }
            "OPERATION_NOT_ALLOWED" { "Firebase'de Email/Password girisi acik degil."; break }
            "API key not valid"     { "Firebase anahtari gecersiz."; break }
            default                 { "Sunucuya baglanilamadi. Internetini kontrol et. $code" }
        }
        throw $text
    }
}

# Giris basariliysa $true doner
function Show-Login {
    [xml]$loginXaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="PloyeX - Oturum Ac" Width="400" SizeToContent="Height" WindowStartupLocation="CenterScreen"
        WindowStyle="None" ResizeMode="NoResize" Background="{DynamicResource BgBrush}" FontFamily="Segoe UI">
  <Window.Resources>
    <Style x:Key="Field" TargetType="Control">
      <Setter Property="Height" Value="40"/>
      <Setter Property="FontSize" Value="14"/>
      <Setter Property="Padding" Value="10,0"/>
      <Setter Property="VerticalContentAlignment" Value="Center"/>
      <Setter Property="Foreground" Value="White"/>
      <Setter Property="Background" Value="{DynamicResource CardBrush}"/>
      <Setter Property="BorderBrush" Value="{DynamicResource HoverLineBrush}"/>
    </Style>
  </Window.Resources>
  <Border BorderBrush="{DynamicResource LineBrush}" BorderThickness="1" Padding="36,16,36,32">
    <StackPanel>
      <Button x:Name="LoginClose" Content="&#x2715;" HorizontalAlignment="Right" Margin="0,0,-22,0" Width="32" Height="28"
              Background="Transparent" BorderThickness="0" Foreground="#9CA3AF" Cursor="Hand" IsCancel="True"/>
      <TextBlock Text="PloyeX" FontSize="30" FontWeight="Bold" HorizontalAlignment="Center" Foreground="{DynamicResource AccentBrush}"/>
      <TextBlock x:Name="LoginTitle" Text="Oturum Ac" FontSize="18" Foreground="White" HorizontalAlignment="Center" Margin="0,8,0,0"/>
      <TextBlock x:Name="LoginInfo" FontSize="12" Foreground="#9CA3AF" TextAlignment="Center" TextWrapping="Wrap" Margin="0,6,0,14"/>
      <TextBlock Text="Kullanici adi" FontSize="12" Foreground="#9CA3AF" Margin="0,6,0,4"/>
      <TextBox x:Name="LoginUser" Style="{StaticResource Field}" CaretBrush="White" MaxLength="40"/>
      <TextBlock Text="Sifre" FontSize="12" Foreground="#9CA3AF" Margin="0,12,0,4"/>
      <PasswordBox x:Name="LoginPass" Style="{StaticResource Field}" CaretBrush="White"/>
      <StackPanel x:Name="LoginRepeatPanel" Visibility="Collapsed">
        <TextBlock Text="Sifre (tekrar)" FontSize="12" Foreground="#9CA3AF" Margin="0,12,0,4"/>
        <PasswordBox x:Name="LoginRepeat" Style="{StaticResource Field}" CaretBrush="White"/>
      </StackPanel>
      <TextBlock x:Name="LoginError" FontSize="12" Foreground="#F87171" TextWrapping="Wrap" Margin="0,10,0,0"/>
      <Button x:Name="LoginOk" Content="Giris Yap" IsDefault="True" Height="40" Margin="0,12,0,0" FontSize="14" FontWeight="SemiBold"
              Cursor="Hand" BorderThickness="0" Background="{DynamicResource AccentBrush}" Foreground="{DynamicResource AccentOnBrush}"/>
      <Button x:Name="LoginSwitch" Margin="0,14,0,0" FontSize="12" Cursor="Hand" HorizontalAlignment="Center"
              Background="Transparent" BorderThickness="0" Foreground="{DynamicResource AccentBrush}"/>
    </StackPanel>
  </Border>
</Window>
'@
    $dlg = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $loginXaml))
    # Ana penceredeki tema renklerini kullan
    foreach ($key in "BgBrush","CardBrush","LineBrush","HoverLineBrush","AccentBrush","AccentOnBrush") {
        $dlg.Resources[$key] = $win.Resources[$key]
    }
    $userBox   = $dlg.FindName("LoginUser")
    $passBox   = $dlg.FindName("LoginPass")
    $repeatBox = $dlg.FindName("LoginRepeat")
    $errorTxt  = $dlg.FindName("LoginError")

    $state = @{ IsNew = $false }
    function Set-LoginMode {
        $new = $state.IsNew
        $dlg.FindName("LoginTitle").Text  = if ($new) { "Hesap Olustur" } else { "Giris Yap" }
        $dlg.FindName("LoginOk").Content  = if ($new) { "Hesap Olustur" } else { "Giris Yap" }
        $dlg.FindName("LoginSwitch").Content = if ($new) { "Zaten hesabin var mi? Giris yap" } else { "Hesabin yok mu? Hesap olustur" }
        $dlg.FindName("LoginRepeatPanel").Visibility = if ($new) { "Visible" } else { "Collapsed" }
        $dlg.FindName("LoginInfo").Text = if ($FIREBASE_KEY) { "Hesabin tum bilgisayarlarinda gecerli. Baska sitedeki sifreni kullanma." }
                                          else { "Hesap sadece bu bilgisayarda saklanir. Baska sitedeki sifreni kullanma." }
        $errorTxt.Text = ""
        $passBox.Clear(); $repeatBox.Clear()
    }
    Set-LoginMode
    $dlg.FindName("LoginSwitch").Add_Click({ $state.IsNew = -not $state.IsNew; Set-LoginMode })

    $dlg.Add_MouseLeftButtonDown({ try { $dlg.DragMove() } catch { } })
    $dlg.Add_ContentRendered({ $dlg.Activate(); [void]$userBox.Focus() })
    $dlg.FindName("LoginOk").Add_Click({
        try {
            $user = $userBox.Text.Trim()
            $pass = $passBox.Password
            if (-not $user -or -not $pass) { $errorTxt.Text = "Kullanici adi ve sifre yaz."; return }
            if ($state.IsNew) {
                if ($user -notmatch '^[A-Za-z0-9_]{3,40}$') { $errorTxt.Text = "Kullanici adi en az 3 karakter: harf (Ingilizce), rakam veya _"; return }
                if ($pass.Length -lt 6) { $errorTxt.Text = "Sifre en az 6 karakter olmali."; return }
                if ($pass -cne $repeatBox.Password) { $errorTxt.Text = "Sifreler ayni degil."; return }
            }
            if ($FIREBASE_KEY) {
                $action = if ($state.IsNew) { "signUp" } else { "signInWithPassword" }
                Invoke-Firebase $action $user $pass
            } elseif ($state.IsNew) {
                if (Test-Path $AccountFile) { $errorTxt.Text = "Bu bilgisayarda zaten hesap var. Giris yap."; return }
                Save-Account $user $pass
            } else {
                if (-not (Test-Path $AccountFile)) { $errorTxt.Text = "Bu bilgisayarda hesap yok. Once hesap olustur."; return }
                $a = Get-Content $AccountFile -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json
                $hash = Get-PasswordHash $pass ([Convert]::FromBase64String($a.Salt))
                if (($user -ne $a.User) -or ($hash -cne $a.Hash)) {
                    $errorTxt.Text = "Kullanici adi veya sifre yanlis."
                    $passBox.Clear()
                    return
                }
            }
            $dlg.DialogResult = $true
        } catch { $errorTxt.Text = "$($_.Exception.Message)" }
    })
    return ($dlg.ShowDialog() -eq $true)
}

# ---------- Acilis animasyonu ----------
function Show-Splash {
    [xml]$splashXaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="PloyeX" Width="520" Height="260" WindowStartupLocation="CenterScreen"
        WindowStyle="None" ResizeMode="NoResize" AllowsTransparency="True" Background="Transparent"
        Topmost="True" FontFamily="Segoe UI">
  <Border x:Name="SplashRoot" Opacity="0" CornerRadius="18" BorderThickness="1" RenderTransformOrigin="0.5,0.5"
          Background="{DynamicResource BgBrush}" BorderBrush="{DynamicResource HoverLineBrush}">
    <Border.RenderTransform>
      <ScaleTransform x:Name="SplashScale" ScaleX="0.85" ScaleY="0.85"/>
    </Border.RenderTransform>
    <StackPanel VerticalAlignment="Center" HorizontalAlignment="Center">
      <TextBlock Text="PloyeX" FontSize="68" FontWeight="Bold" HorizontalAlignment="Center"
                 Foreground="{DynamicResource AccentBrush}"/>
      <TextBlock Text="Performance Toolkit" FontSize="15" Foreground="#9CA3AF" HorizontalAlignment="Center"/>
    </StackPanel>
  </Border>
</Window>
'@
    $splash = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $splashXaml))
    foreach ($key in "BgBrush","HoverLineBrush","AccentBrush") { $splash.Resources[$key] = $win.Resources[$key] }

    # Zaman (ms) ve deger ciftlerinden animasyon olusturur
    function New-Frames($points) {
        $a = New-Object Windows.Media.Animation.DoubleAnimationUsingKeyFrames
        foreach ($pt in $points) {
            $f = New-Object Windows.Media.Animation.EasingDoubleKeyFrame
            $f.KeyTime = [Windows.Media.Animation.KeyTime]::FromTimeSpan([TimeSpan]::FromMilliseconds($pt[0]))
            $f.Value = $pt[1]
            $ease = New-Object Windows.Media.Animation.CubicEase
            $ease.EasingMode = "EaseInOut"
            $f.EasingFunction = $ease
            [void]$a.KeyFrames.Add($f)
        }
        return $a
    }

    $splash.Add_ContentRendered({
        $root  = $splash.FindName("SplashRoot")
        $scale = $splash.FindName("SplashScale")
        # Belirir, bekler, buyuyerek kaybolur
        $fade = New-Frames @(@(0, 0), @(600, 1), @(1700, 1), @(2400, 0))
        $zoom = New-Frames @(@(0, 0.85), @(600, 1), @(1700, 1.03), @(2400, 1.25))
        $fade.Add_Completed({ $splash.Close() })
        $scale.BeginAnimation([Windows.Media.ScaleTransform]::ScaleXProperty, $zoom)
        $scale.BeginAnimation([Windows.Media.ScaleTransform]::ScaleYProperty, $zoom)
        $root.BeginAnimation([Windows.UIElement]::OpacityProperty, $fade)
    })
    [void]$splash.ShowDialog()
}

# ---------- Baslat ----------
# mmiittrr00
Load-Theme
[void](Apply-Theme $Theme.Accent $Theme.Bg)
Write-Log "PloyeX hazir. Once 'Geri Yukleme Noktasi' secmeni oneririm."
Show-Console $false
if (-not (Show-Login)) {
    $liveTimer.Stop(); $live.Stop = $true
    Show-Console $true
    return
}
# Animasyon calismazsa uygulama yine de acilir
try { Show-Splash } catch { Write-Log "[!] Acilis animasyonu gosterilemedi." }
$win.Add_ContentRendered({
    $in = New-Object Windows.Media.Animation.DoubleAnimation(0, 1, [Windows.Duration][TimeSpan]::FromMilliseconds(500))
    $win.Content.BeginAnimation([Windows.UIElement]::OpacityProperty, $in)
    $win.Activate()
})
[void]$win.ShowDialog()
Show-Console $true
