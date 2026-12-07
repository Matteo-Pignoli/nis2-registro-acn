-- =============================================================================
-- Registro NIS2 / ACN - query/04_punti_contatto.sql
-- PUNTI DI CONTATTO E RESPONSABILITÀ in carica alla data di riferimento
-- =============================================================================
\ir 00_parametri.sql

\echo '--- A) Vista di riferimento nis2.v_punti_contatto'
SELECT pc.ruolo,
       pc.nome || ' ' || pc.cognome AS persona,
       pc.qualifica,
       pc.email,
       pc.telefono,
       pc.data_inizio,
       pc.data_fine,
       pc.atto_nomina
  FROM nis2.v_punti_contatto pc
 WHERE pc.organizzazione_cf = :'cf'
 ORDER BY pc.ruolo_ordine, pc.cognome;

\echo '--- B) Query autonoma: ruoli obbligatori e relativo titolare (vuoto = da designare)'
SELECT r.denominazione AS ruolo,
       coalesce(p.nome || ' ' || p.cognome, '*** DA DESIGNARE ***') AS titolare,
       p.email
  FROM nis2.ruolo r
 CROSS JOIN (SELECT id FROM nis2.organizzazione WHERE codice_fiscale = :'cf') o
  LEFT JOIN nis2.incarico i ON i.organizzazione_id = o.id
                           AND i.ruolo_codice = r.codice
                           AND i.data_inizio <= nis2.fn_data_riferimento()
                           AND (i.data_fine IS NULL OR i.data_fine >= nis2.fn_data_riferimento())
  LEFT JOIN nis2.persona p  ON p.id = i.persona_id
 WHERE r.obbligatorio
 ORDER BY r.ordine;

\echo '--- C) Storia degli incarichi di punto di contatto e sostituto'
SELECT r.denominazione AS ruolo,
       p.nome || ' ' || p.cognome AS persona,
       i.data_inizio,
       i.data_fine,
       CASE WHEN i.data_inizio <= nis2.fn_data_riferimento()
                 AND (i.data_fine IS NULL OR i.data_fine >= nis2.fn_data_riferimento())
            THEN 'in carica' ELSE 'cessato' END AS stato
  FROM nis2.incarico i
  JOIN nis2.organizzazione o ON o.id = i.organizzazione_id
  JOIN nis2.ruolo r          ON r.codice = i.ruolo_codice
  JOIN nis2.persona p        ON p.id = i.persona_id
 WHERE o.codice_fiscale = :'cf'
   AND i.ruolo_codice IN ('PDC', 'SPDC')
 ORDER BY r.ordine, i.data_inizio;
