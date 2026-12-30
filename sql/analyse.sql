-- =====================================================================
-- analyse.sql : réponses aux quatre questions de la direction
-- Usage : psql -d olist -f sql/analyse.sql
-- Règle : un taux = rapport de deux sommes, jamais une moyenne de taux.
-- Règle : délai, retard et note s'agrègent au niveau commande (v_commande).
-- CA = somme des prix, hors frais de port, tous statuts confondus.
-- =====================================================================
\set ON_ERROR_STOP on
SET client_encoding = 'UTF8';
\pset null '-'

-- ############################ VENTES ################################

\echo '=== V1. CA, commandes, panier moyen par mois, évolution (LAG)'
-- Les mois viennent de dim_date (LEFT JOIN), ce qui fait apparaître novembre 2016 (aucune vente) et garde LAG exact.
WITH mois AS (
  SELECT d.annee_mois, coalesce(sum(f.prix), 0) AS ca, count(DISTINCT f.order_id) AS nb_commandes
  FROM dw.dim_date d
  LEFT JOIN dw.fait_ventes f ON f.date_achat_key = d.date_key
  WHERE d.date_jour BETWEEN '2016-09-01' AND '2018-09-30'
  GROUP BY d.annee_mois)
SELECT annee_mois, ca, nb_commandes,
       round(ca / nullif(nb_commandes, 0), 2) AS panier_moyen,
       round(100 * (ca - lag(ca) OVER w) / nullif(lag(ca) OVER w, 0), 1) AS evolution_pct
FROM mois WINDOW w AS (ORDER BY annee_mois) ORDER BY annee_mois;
-- Interprétation : Le CA de janvier à août passe de 3,11 M R$ en 2017 à 7,39 M R$ en 2018 (+137 %), avec un pic à 1,01 M R$ en novembre 2017 (Black Friday).
-- La croissance vient du volume : le panier moyen reste stable (137,2 puis 137,4 R$), et le CA plafonne entre 0,85 et 1,0 M R$ depuis mars 2018.
-- Attention : 2016 et septembre 2018 sont incomplets, leurs évolutions ne s'interprètent pas.

\echo '=== V2. Top 10 des catégories et part du CA total'
SELECT rank() OVER (ORDER BY sum(f.prix) DESC) AS rang, p.categorie_en, sum(f.prix) AS ca,
       round(100 * sum(f.prix) / sum(sum(f.prix)) OVER (), 2) AS part_pct,
       round(100 * sum(sum(f.prix)) OVER (ORDER BY sum(f.prix) DESC) / sum(sum(f.prix)) OVER (), 2) AS part_cumulee_pct
FROM dw.fait_ventes f JOIN dw.dim_produit p USING (produit_key)
GROUP BY p.categorie_en ORDER BY ca DESC LIMIT 10;
-- Interprétation : Dix catégories sur 74 (« unknown » compris) font 62,4 % du CA ; health_beauty (9,3 %) et watches_gifts (8,9 %) sont en tête.
-- Aucune catégorie ne dépasse 10 % : le CA est diversifié, sans dépendance à un seul marché.

\echo '=== V3. CA par État et par catégorie, avec sous-totaux (ROLLUP)'
SELECT CASE WHEN grouping(g.etat) = 1 THEN 'TOTAL GÉNÉRAL' ELSE g.etat END AS etat,
       CASE WHEN grouping(p.categorie_en) = 1 THEN 'Sous-total' ELSE p.categorie_en END AS categorie,
       sum(f.prix) AS ca, count(DISTINCT f.order_id) AS nb_commandes,
       round(sum(f.prix) / count(DISTINCT f.order_id), 2) AS panier_moyen
FROM dw.fait_ventes f
JOIN dw.dim_geographie g ON g.geo_key = f.geo_client_key
JOIN dw.dim_produit p USING (produit_key)
GROUP BY ROLLUP (g.etat, p.categorie_en)
ORDER BY grouping(g.etat), g.etat, grouping(p.categorie_en) DESC, ca DESC;
-- Interprétation : São Paulo fait 38,3 % du CA, et SP + RJ + MG réunis 63,4 %.
-- Le panier moyen est plus faible à São Paulo (125,75 R$) que dans les États éloignés (216,67 R$ en Paraíba), où l'on commande moins souvent mais plus cher.

\echo '=== V4. CA brut (tous statuts) et CA des commandes livrées'
SELECT sum(prix) AS ca_brut, sum(prix) FILTER (WHERE est_livree) AS ca_livre,
       round(100 * sum(prix) FILTER (WHERE est_livree) / sum(prix), 1) AS part_livree_pct
FROM dw.fait_ventes;
-- Interprétation : Les commandes livrées font 13,22 M R$, soit 97,3 % du CA brut : la définition retenue ne change pas les conclusions.
-- Les commandes annulées ne pèsent que 0,7 % du CA brut ; le reste est en cours (expédié, facturé, en préparation).

-- ########################### LIVRAISON ##############################

\echo '=== L1. Délai moyen et taux de retard par État du client'
SELECT g.etat, g.nom_etat, g.region, count(*) AS livrees,
       round(sum(c.delai_livraison_jours)::numeric / count(*), 1) AS delai_moyen_j,
       count(*) FILTER (WHERE c.est_en_retard) AS en_retard,
       round(100.0 * count(*) FILTER (WHERE c.est_en_retard) / count(*), 2) AS taux_retard_pct
FROM dw.v_commande c JOIN dw.dim_geographie g ON g.geo_key = c.geo_client_key
WHERE c.est_livree
GROUP BY g.etat, g.nom_etat, g.region ORDER BY taux_retard_pct DESC;
SELECT count(*) AS livrees, round(avg(delai_livraison_jours), 1) AS delai_moyen_j,
       count(*) FILTER (WHERE est_en_retard) AS en_retard,
       round(100.0 * count(*) FILTER (WHERE est_en_retard) / count(*), 2) AS taux_retard_pct
FROM dw.v_commande WHERE est_livree;
-- Interprétation : 93,2 % des commandes livrées arrivent à temps, en 12,5 jours en moyenne, mais le délai va de 8,7 jours (SP) à 29,3 jours (Roraima).
-- Délai long ne veut pas dire retard : l'Amazonas attend 26,4 jours mais n'a que 2,8 % de retards, car la date promise y est plus prudente.

\echo '=== L2. Les 5 États les plus mal servis (taux de retard)'
SELECT rank() OVER (ORDER BY count(*) FILTER (WHERE c.est_en_retard)::numeric / count(*) DESC) AS rang,
       g.nom_etat, count(*) AS livrees,
       round(100.0 * count(*) FILTER (WHERE c.est_en_retard) / count(*), 2) AS taux_retard_pct,
       round(sum(c.delai_livraison_jours)::numeric / count(*), 1) AS delai_moyen_j
FROM dw.v_commande c JOIN dw.dim_geographie g ON g.geo_key = c.geo_client_key
WHERE c.est_livree
GROUP BY g.nom_etat ORDER BY rang LIMIT 5;
-- Interprétation : Les cinq États les plus mal servis sont tous dans le Nord-Est, avec 14 à 21 % de retards contre 6,8 % au niveau national.
-- Ils ne pèsent que 7,7 % des retards du pays ; Rio de Janeiro (12,1 % de retards) en concentre à lui seul 22,9 % (voir R2).

-- ########################## SATISFACTION ############################

\echo '=== S1. Note moyenne : à temps ou en retard'
SELECT CASE WHEN est_en_retard THEN 'En retard' ELSE 'À temps' END AS livraison,
       count(note) AS commandes_notees, round(sum(note)::numeric / count(note), 2) AS note_moyenne,
       round(100.0 * count(*) FILTER (WHERE note <= 2) / count(note), 1) AS part_mecontents_pct
FROM dw.v_commande WHERE est_livree AND note IS NOT NULL
GROUP BY est_en_retard ORDER BY est_en_retard;
-- Interprétation : La note moyenne passe de 4,29 à temps à 2,27 en retard, et la part de mécontents (note <= 2) de 9,3 % à 62,4 %.
-- Le lien est très fort, mais il s'agit d'une association : 74,5 % des clients en retard reçoivent l'enquête avant leur colis (voir R1).

\echo '=== S2. Note moyenne selon le nombre de jours de retard'
SELECT CASE WHEN retard_jours <= 0 THEN '0 (à temps)' WHEN retard_jours <= 3 THEN '1 à 3'
            WHEN retard_jours <= 7 THEN '4 à 7' ELSE 'plus de 7' END AS jours_retard,
       count(note) AS commandes_notees, round(sum(note)::numeric / count(note), 2) AS note_moyenne,
       round(100.0 * count(*) FILTER (WHERE note <= 2) / count(note), 1) AS part_mecontents_pct
FROM dw.v_commande WHERE est_livree AND note IS NOT NULL
GROUP BY 1 ORDER BY min(retard_jours);
-- Interprétation : La note baisse à chaque palier : 4,29 à temps, 3,29 pour 1 à 3 jours, 2,10 pour 4 à 7 jours, 1,70 au-delà.
-- La rupture se situe après 3 jours : la part de mécontents double, de 32 % à 68 %.

-- ############################ VENDEURS ##############################

\echo '=== E1. Classement des vendeurs par CA dans chaque État (3 premiers)'
WITH v AS (
  SELECT ve.etat, ve.seller_id, sum(f.prix) AS ca, count(DISTINCT f.order_id) AS nb_commandes,
         rank() OVER (PARTITION BY ve.etat ORDER BY sum(f.prix) DESC) AS rang,
         round(100 * sum(f.prix) / sum(sum(f.prix)) OVER (PARTITION BY ve.etat), 1) AS part_etat_pct
  FROM dw.fait_ventes f JOIN dw.dim_vendeur ve USING (vendeur_key)
  GROUP BY ve.etat, ve.seller_id)
SELECT * FROM v WHERE rang <= 3 ORDER BY etat, rang;

\echo '=== E1 bis. Concentration du CA entre vendeurs'
WITH v AS (SELECT vendeur_key, sum(prix) AS ca, percent_rank() OVER (ORDER BY sum(prix) DESC) AS pr
           FROM dw.fait_ventes GROUP BY 1)
SELECT count(*) AS vendeurs, count(*) FILTER (WHERE pr <= 0.10) AS top_10pct,
       round(100 * sum(ca) FILTER (WHERE pr <= 0.10) / sum(ca), 1) AS part_ca_top_10pct FROM v;
-- Interprétation : Les ventes sont concentrées : 10 % des vendeurs (310) font 67,6 % du CA, et le premier vendeur est à São Paulo (229 473 R$).
-- Hors du Sud-Est, un seul vendeur porte souvent l'État (78 % du CA de Bahia, 61 % du Pernambouc) : son départ serait un risque.

\echo '=== E2. Vendeurs à problème : au moins 20 commandes et note < 3'
-- DISTINCT : une commande de 3 articles du même vendeur compte pour une note.
WITH cv AS (SELECT DISTINCT vendeur_key, order_id, note, est_livree, est_en_retard FROM dw.fait_ventes),
     ca AS (SELECT vendeur_key, sum(prix) AS ca FROM dw.fait_ventes GROUP BY 1)
SELECT ve.seller_id, ve.etat, count(*) AS nb_commandes, ca.ca,
       round(sum(cv.note)::numeric / count(cv.note), 2) AS note_moyenne,
       round(100.0 * count(*) FILTER (WHERE est_en_retard) / nullif(count(*) FILTER (WHERE est_livree), 0), 1) AS taux_retard_pct
FROM cv JOIN ca USING (vendeur_key) JOIN dw.dim_vendeur ve USING (vendeur_key)
GROUP BY ve.seller_id, ve.etat, ca.ca
HAVING count(*) >= 20 AND sum(cv.note)::numeric / count(cv.note) < 3
ORDER BY note_moyenne;
-- Interprétation : Sept vendeurs sont en dessous de 3 ; ils pèsent 433 commandes et 80 388 R$, soit 0,6 % du CA : agir coûte peu.
-- Le retard n'explique pas tout : ffff564a... est noté 2,10 sans aucun retard, ce qui oriente vers le produit ou le service.

-- ########### CHIFFRES D'APPUI DES RECOMMANDATIONS ###################

\echo '=== R1. Enquête envoyée avant la livraison'
SELECT c.est_en_retard, count(*) AS commandes_notees,
       round(100.0 * count(*) FILTER (WHERE da.date_jour < dl.date_jour) / count(*), 1) AS avis_demande_avant_livraison_pct
FROM dw.v_commande c JOIN dw.dim_date_avis da ON da.date_key = c.date_avis_key
JOIN dw.dim_date_livraison dl ON dl.date_key = c.date_livraison_key
WHERE c.est_livree AND c.note IS NOT NULL GROUP BY 1 ORDER BY 1;

\echo '=== R2. Poids des grands États dans les retards'
SELECT g.etat, count(*) FILTER (WHERE est_en_retard) AS en_retard,
       round(100.0 * count(*) FILTER (WHERE est_en_retard) / sum(count(*) FILTER (WHERE est_en_retard)) OVER (), 1) AS part_des_retards_pct,
       round(100.0 * count(*) / sum(count(*)) OVER (), 1) AS part_des_livraisons_pct
FROM dw.v_commande c JOIN dw.dim_geographie g ON g.geo_key = c.geo_client_key
WHERE est_livree GROUP BY 1 ORDER BY 2 DESC LIMIT 5;

\echo '=== R3. Commandes à plusieurs vendeurs'
SELECT nb_vendeurs > 1 AS plusieurs_vendeurs, count(note) AS commandes_notees,
       round(avg(note), 2) AS note_moyenne,
       round(100.0 * count(*) FILTER (WHERE note <= 2) / count(note), 1) AS part_mecontents_pct
FROM dw.v_commande WHERE est_livree AND note IS NOT NULL GROUP BY 1 ORDER BY 1;

\echo '=== R4. Retards par mois d''achat'
SELECT d.annee_mois, count(*) AS livrees,
       round(100.0 * count(*) FILTER (WHERE est_en_retard) / count(*), 1) AS taux_retard_pct
FROM dw.v_commande c JOIN dw.dim_date_achat d ON d.date_key = c.date_achat_key
WHERE est_livree GROUP BY 1 ORDER BY 1;

\echo '=== R5. CA par statut et clients fidèles'
SELECT s.libelle, sum(f.prix) AS ca, round(100 * sum(f.prix) / sum(sum(f.prix)) OVER (), 2) AS part_pct
FROM dw.fait_ventes f JOIN dw.dim_statut s USING (statut_key) GROUP BY 1 ORDER BY 2 DESC;
SELECT count(*) AS clients, count(*) FILTER (WHERE est_client_fidele) AS fideles,
       round(100.0 * count(*) FILTER (WHERE est_client_fidele) / count(*), 2) AS fideles_pct
FROM dw.dim_client WHERE client_key > 0;
\echo '=== R6. Rio de Janeiro : retards concentrés de novembre 2017 à mars 2018'
SELECT d.annee_mois BETWEEN '2017-11' AND '2018-03' AS periode_de_pointe, count(*) AS livrees,
       count(*) FILTER (WHERE est_en_retard) AS en_retard,
       round(100.0 * count(*) FILTER (WHERE est_en_retard) / count(*), 1) AS taux_retard_pct
FROM dw.v_commande c JOIN dw.dim_geographie g ON g.geo_key = c.geo_client_key
JOIN dw.dim_date_achat d ON d.date_key = c.date_achat_key
WHERE est_livree AND g.etat = 'RJ' GROUP BY 1 ORDER BY 1;

\echo '=== R7. Mécontents des vendeurs à surveiller'
WITH cv AS (SELECT DISTINCT vendeur_key, order_id, note FROM dw.fait_ventes),
     s AS (SELECT vendeur_key FROM cv GROUP BY 1 HAVING count(*) >= 20 AND avg(note) < 3)
SELECT count(DISTINCT vendeur_key) AS vendeurs, count(*) AS commandes, count(note) AS notees,
       count(*) FILTER (WHERE note <= 2) AS mecontents,
       round(100.0 * count(*) FILTER (WHERE note <= 2) / count(note), 1) AS part_mecontents_pct
FROM cv JOIN s USING (vendeur_key);
\echo '=== R8. Effectifs du modèle : commandes livrées et notées'
SELECT count(*) AS livrees_notees,
       count(*) FILTER (WHERE da.date_jour < '2018-05-27' AND dv.date_jour < '2018-05-27')  AS apprentissage,
       count(*) FILTER (WHERE da.date_jour < '2018-05-27' AND dv.date_jour >= '2018-05-27') AS exclues_avis_apres_coupure,
       count(*) FILTER (WHERE da.date_jour >= '2018-05-27') AS test
FROM dw.v_commande c JOIN dw.dim_date_achat da ON da.date_key = c.date_achat_key
JOIN dw.dim_date_avis dv ON dv.date_key = c.date_avis_key
WHERE c.est_livree AND c.note IS NOT NULL;
\echo '=== R9. Date de l''enquête : commandes livrées en retard'
SELECT count(*) AS en_retard_notees,
       count(*) FILTER (WHERE dv.date_jour < dl.date_jour) AS enquete_avant_colis,
       round(100.0 * count(*) FILTER (WHERE dv.date_jour < dl.date_jour) / count(*), 1) AS part_pct,
       percentile_cont(0.5) WITHIN GROUP (ORDER BY dv.date_jour - de.date_jour)
           FILTER (WHERE dv.date_jour < dl.date_jour) AS mediane_jours_apres_date_promise
FROM dw.v_commande c
JOIN dw.dim_date dv ON dv.date_key = c.date_avis_key
JOIN dw.dim_date dl ON dl.date_key = c.date_livraison_key
JOIN dw.dim_date de ON de.date_key = c.date_estimee_key
WHERE c.est_en_retard AND c.note IS NOT NULL;
\echo 'analyse.sql : OK'
