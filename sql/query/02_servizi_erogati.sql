-- =============================================================================
-- Registro NIS2 / ACN - query/02_servizi_erogati.sql
-- ELENCO CATEGORIZZATO DI ATTIVITÀ E SERVIZI (art. 30 D.Lgs. 138/2024)
-- Per ogni servizio: macro-area, categoria pre-assegnata secondo il modello applicabile
-- (Allegato 1 o 2 della Determinazione ACN 155238/2026), categoria attribuita e
-- motivazione dell'eventuale scostamento. I servizi del Perimetro sono esclusi.
-- =============================================================================
\ir 00_parametri.sql

\echo '--- A) Uso della vista di riferimento nis2.v_servizi_erogati'
SELECT se.macro_area,
       se.codice,
       se.denominazione,
       se.categoria_preassegnata,
       se.categoria_attribuita,
       CASE WHEN se.scostamento THEN 'sì' ELSE 'no' END AS scostamento,
       se.ambito,
       se.responsabile,
       se.rto_ore,
       se.numero_asset
  FROM nis2.v_servizi_erogati se
 WHERE se.organizzazione_cf = :'cf'
   AND se.incluso_elenco_acn
 ORDER BY se.macro_area_ordine, se.codice;

\echo '--- B) Query autonoma equivalente'
SELECT ma.denominazione  AS macro_area,
       s.codice,
       s.denominazione,
       crp.denominazione AS categoria_preassegnata,
       cra.denominazione AS categoria_attribuita,
       s.motivazione_scostamento
  FROM nis2.servizio s
  JOIN nis2.organizzazione o            ON o.id = s.organizzazione_id
  JOIN nis2.macro_area ma               ON ma.codice = s.macro_area_codice
  JOIN nis2.categoria_rilevanza cra     ON cra.codice = s.categoria_codice
  JOIN nis2.categoria_predefinita cp    ON cp.macro_area_codice = s.macro_area_codice
                                       AND cp.modello_codice = nis2.fn_modello_organizzazione(o.id)
  JOIN nis2.categoria_rilevanza crp     ON crp.codice = cp.categoria_codice
 WHERE o.codice_fiscale = :'cf'
   AND s.stato <> 'CESSATO'
   AND NOT s.soggetto_perimetro
 ORDER BY ma.ordine, s.codice;

\echo '--- C) Riepilogo per categoria di rilevanza'
SELECT se.categoria_attribuita AS categoria,
       count(*)                AS servizi,
       count(*) FILTER (WHERE se.scostamento) AS con_scostamento
  FROM nis2.v_servizi_erogati se
 WHERE se.organizzazione_cf = :'cf'
   AND se.incluso_elenco_acn
 GROUP BY se.categoria_attribuita, se.categoria_livello
 ORDER BY se.categoria_livello DESC;
