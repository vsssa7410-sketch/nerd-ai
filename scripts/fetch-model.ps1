$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$dest = Join-Path $root "NERDAI\Resources\Qwen3-0.6B-Q4_K_M.gguf"
$url = "https://huggingface.co/unsloth/Qwen3-0.6B-GGUF/resolve/main/Qwen3-0.6B-Q4_K_M.gguf?download=true"

if ((Test-Path $dest) -and ((Get-Item $dest).Length -gt 300MB)) {
    Write-Host "Model already present: $dest"
    exit 0
}

New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dest) | Out-Null
Write-Host "Downloading Qwen3-0.6B-Q4_K_M.gguf (~397 MB)..."
$script = @"
const fs = require('fs');
const url = process.argv[1];
const dest = process.argv[2];
(async () => {
  const res = await fetch(url);
  if (!res.ok) throw new Error('HTTP ' + res.status);
  const total = Number(res.headers.get('content-length') || 0);
  const out = fs.createWriteStream(dest);
  let done = 0, last = 0;
  for await (const chunk of res.body) {
    out.write(chunk);
    done += chunk.length;
    const now = Date.now();
    if (now - last > 1500) {
      last = now;
      process.stdout.write('\r' + (done / 1048576).toFixed(1) + ' / ' + (total / 1048576).toFixed(1) + ' MB');
    }
  }
  await new Promise(r => out.end(r));
  console.log('\nSaved to ' + dest);
})().catch(e => { console.error(e); process.exit(1); });
"@
$tmp = Join-Path $env:TEMP "nerd-fetch-model.js"
Set-Content -Path $tmp -Value $script -Encoding UTF8
& node $tmp $url $dest
if ($LASTEXITCODE -ne 0) { throw "Model download failed" }
Remove-Item $tmp -ErrorAction SilentlyContinue
