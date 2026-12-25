# Tạo khoá ký APK cho Lịch Ta. Chạy một lần duy nhất trên máy Windows của chủ
# dự án, không cần cài thêm gì. Khoá chỉ nằm trên máy đó, không gửi đi đâu.
$ErrorActionPreference = 'Stop'

function New-LichTaKey {
    $folder = Join-Path $env:USERPROFILE 'LichTa-khoa-ky'
    if (Test-Path $folder) {
        # Ghi đè khoá cũ là mất luôn khả năng cập nhật app đã phát hành.
        Write-Host "Đã có thư mục $folder, không tạo lại để khỏi mất khoá cũ." -ForegroundColor Yellow
        return
    }

    $bytes = New-Object byte[] 24
    $random = [Security.Cryptography.RandomNumberGenerator]::Create()
    $random.GetBytes($bytes)
    $password = -join ($bytes | ForEach-Object { $_.ToString('x2') })

    $cert = New-SelfSignedCertificate -Type Custom -Subject 'CN=Lich Ta' `
        -KeyAlgorithm RSA -KeyLength 4096 -HashAlgorithm SHA256 `
        -KeyUsage DigitalSignature -KeyExportPolicy Exportable `
        -NotAfter (Get-Date).AddYears(50) -CertStoreLocation Cert:\CurrentUser\My
    try {
        New-Item -ItemType Directory $folder | Out-Null
        $pfx = Join-Path $folder 'lich-ta.pfx'
        $secure = ConvertTo-SecureString $password -AsPlainText -Force
        Export-PfxCertificate -Cert $cert -FilePath $pfx -Password $secure `
            -ChainOption EndEntityCertOnly | Out-Null
    }
    finally {
        # Khoá chỉ nên nằm trong thư mục vừa tạo, không để lại trong Windows.
        Remove-Item "Cert:\CurrentUser\My\$($cert.Thumbprint)" -DeleteKey
    }

    $base64 = [Convert]::ToBase64String([IO.File]::ReadAllBytes($pfx))
    [IO.File]::WriteAllText((Join-Path $folder 'KEYSTORE_BASE64.txt'), $base64)
    [IO.File]::WriteAllText((Join-Path $folder 'KEYSTORE_PASSWORD.txt'), $password)

    Write-Host "Xong. Khoá nằm ở: $folder" -ForegroundColor Green
    Write-Host 'Chép cả thư mục này ra USB cất kỹ. Mất nó là không cập nhật app được nữa.'
    if (-not $env:CI) { Invoke-Item $folder }
}

New-LichTaKey
