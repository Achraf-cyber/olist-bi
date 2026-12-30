# Rejoue tout le projet sur une base neuve. À lancer depuis la racine du projet :
#   pwsh -File executer_tout.ps1                          serveur du projet (port 5440)
#   pwsh -File executer_tout.ps1 -Port 5432 -User postgres   votre propre serveur
# Pour un serveur avec mot de passe, définir d'abord $env:PGPASSWORD.
param([string]$Base='olist',[int]$Port=5440,[string]$User='postgres',[string]$Bin='C:\Program Files\PostgreSQL\18\bin',[switch]$SansNotebook)
$ErrorActionPreference='Stop'; Set-Location $PSScriptRoot
$env:PGHOST='localhost'; $env:PGPORT="$Port"; $env:PGUSER=$User; $env:PGDATABASE=$Base; $env:PGCLIENTENCODING='UTF8'; $env:PYTHONIOENCODING='utf-8'
[Console]::OutputEncoding=[Text.Encoding]::UTF8
function Ok($quoi){ if($LASTEXITCODE -ne 0){ throw "Échec : $quoi" } }
$existe = & "$Bin\psql.exe" -d postgres -Atc "SELECT 1 FROM pg_database WHERE datname='$Base'"; Ok 'connexion au serveur'
if(-not $existe){ & "$Bin\createdb.exe" $Base; Ok 'createdb' }
foreach($f in 'creation','etl','analyse'){ & "$Bin\psql.exe" -d $Base -q -P pager=off -f "sql/$f.sql"; Ok $f }
if($SansNotebook){ & .\.venv\Scripts\python.exe notebook\ecrire_scores.py; Ok 'scores' }
else { & .\.venv\Scripts\python.exe -m nbconvert --to notebook --execute --inplace notebook\prediction_mecontents.ipynb; Ok 'notebook' }
Write-Host 'Terminé. Ouvrir dashboard\Olist.pbix puis cliquer sur Actualiser.'
