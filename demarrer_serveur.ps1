# Démarre le serveur PostgreSQL dédié au projet (port 5440, accessible depuis ce PC seulement).
# Il est séparé de votre serveur habituel (port 5432). Arrêt : pwsh -File demarrer_serveur.ps1 -Arreter
param([switch]$Arreter)
$bin='C:\Program Files\PostgreSQL\18\bin'; $data="$env:LOCALAPPDATA\olist_pg"
if($Arreter){ & "$bin\pg_ctl.exe" -D $data -m fast stop; return }
& "$bin\pg_isready.exe" -h localhost -p 5440 -q
if($LASTEXITCODE -ne 0){ Start-Process "$bin\pg_ctl.exe" -ArgumentList "-D `"$data`" -l `"$data\server.log`" -w start" -WindowStyle Hidden; Start-Sleep 4 }
& "$bin\pg_isready.exe" -h localhost -p 5440
