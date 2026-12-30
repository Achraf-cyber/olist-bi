# Projet BI Olist

Étudiants : Simbre Achraf et Soulama Doubie Judicael Noé  
Encadrement : El Ayat Nisrin

| Livrable | Fichier |
|---|---|
| Schéma et justification | `docs/schema_etoile.drawio`, `docs/justification_schema.docx` (et `.pdf`) |
| Scripts SQL, à exécuter dans cet ordre | `sql/creation.sql`, `sql/etl.sql`, `sql/analyse.sql` |
| Tableau de bord et captures | `dashboard/Olist.pbix`, `dashboard/captures/` |
| Rapport et soutenance | `docs/rapport.docx`, `docs/soutenance_v2.pptx` (et `.pdf`) |
| Défi IA | `notebook/prediction_mecontents.ipynb`, `notebook/ecrire_scores.py`, `sql/apprentissage.sql` |
| Tutoriel (anglais) | `tutoriel/tutoriel_olist.mp4`, sous-titres `.srt`, scripts simplifiés `00` à `08` |

`dashboard/Olist.pbip` et ses deux dossiers sont la version texte du même tableau de bord.

## Rejouer le projet

1. Télécharger le [jeu de données Kaggle](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce) et extraire les CSV dans `data/raw/`.
2. Installer Python : `python -m venv .venv` puis `.venv\Scripts\pip install -r requirements.txt`.
3. Lancer `pwsh -File executer_tout.ps1 -Port 5432 -User postgres` (définir `$env:PGPASSWORD` avant).

Ou à la main, depuis la racine du projet :

```
createdb olist
psql -d olist -f sql/creation.sql
psql -d olist -f sql/etl.sql
psql -d olist -f sql/analyse.sql
```

`creation.sql` et `etl.sql` vident les scores : relancer ensuite `python notebook/ecrire_scores.py`.

## Serveur du projet sur ce PC

`pwsh -File demarrer_serveur.ps1` démarre un PostgreSQL séparé sur le port 5440 (utilisateur `postgres`, sans mot de passe, local uniquement). À relancer après un redémarrage du PC.
Dans Power BI, le serveur et la base se changent dans Transformer les données > Modifier les paramètres.
