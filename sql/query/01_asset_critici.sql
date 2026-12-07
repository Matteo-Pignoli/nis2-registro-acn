-- =============================================================================
-- Registro NIS2 / ACN - query/01_asset_critici.sql
-- ELENCO DEGLI ASSET CRITICI DI UN'AZIENDA
-- Un asset è critico se la sua criticità effettiva è ALTA o CRITICA (>= 3), dove la
-- criticità effettiva è il massimo tra: criticità dichiarata (R/I/D), criticità derivata
-- dai servizi supportati e criticità ereditata dagli asset che ne dipendono.
-- =============================================================================
\ir 00_parametri.sql

\echo '--- A) Uso della vista di riferimento nis2.v_asset_critici'
SELECT ac.codice,
       ac.denominazione,
       ac.tipo_asset,
       ac.criticita,
       ac.origine_criticita,
       ac.criticita_dichiarata  AS dich,
       ac.criticita_da_servizi  AS da_serv,
       ac.responsabile,
       ac.servizi_supportati,
       ac.fornitori
  FROM nis2.v_asset_critici ac
 WHERE ac.organizzazione_cf = :'cf'
 ORDER BY ac.criticita_effettiva DESC, ac.codice;

\echo '--- B) Query autonoma equivalente (a scopo didattico): CTE ricorsiva sul grafo'
WITH RECURSIVE
org AS (
    SELECT id FROM nis2.organizzazione WHERE codice_fiscale = :'cf'
),
in_esercizio AS (
    SELECT a.*
      FROM nis2.asset a
      JOIN org ON org.id = a.organizzazione_id
     WHERE (a.data_attivazione IS NULL OR a.data_attivazione <= nis2.fn_data_riferimento())
       AND (a.data_dismissione IS NULL OR a.data_dismissione > nis2.fn_data_riferimento())
),
-- criticità propria = max(dichiarata, categoria dei servizi supportati)
propria AS (
    SELECT ie.id,
           GREATEST(GREATEST(ie.riservatezza, ie.integrita, ie.disponibilita),
                    coalesce(max(CASE sa.tipo_supporto WHEN 'PRIMARIO' THEN cr.livello ELSE cr.livello - 1 END), 0)) AS crit
      FROM in_esercizio ie
      LEFT JOIN nis2.servizio_asset sa      ON sa.asset_id = ie.id
      LEFT JOIN nis2.servizio s             ON s.id = sa.servizio_id AND s.stato <> 'CESSATO'
      LEFT JOIN nis2.categoria_rilevanza cr ON cr.codice = s.categoria_codice
     GROUP BY ie.id, ie.riservatezza, ie.integrita, ie.disponibilita
),
-- la criticità scende da chi dipende verso ciò da cui dipende
propagata(asset_id, crit) AS (
    SELECT id, crit FROM propria
    UNION
    SELECT d.asset_richiesto_id, p.crit
      FROM propagata p
      JOIN nis2.dipendenza_asset d ON d.asset_id = p.asset_id
      JOIN in_esercizio ie         ON ie.id = d.asset_richiesto_id
)
SELECT ie.codice,
       ie.denominazione,
       lc.denominazione AS criticita_effettiva,
       p.nome || ' ' || p.cognome AS responsabile
  FROM (SELECT asset_id, max(crit) AS crit FROM propagata GROUP BY asset_id) m
  JOIN in_esercizio ie           ON ie.id = m.asset_id
  JOIN nis2.livello_criticita lc ON lc.livello = m.crit
  LEFT JOIN nis2.persona p       ON p.id = ie.responsabile_id
 WHERE m.crit >= 3
 ORDER BY m.crit DESC, ie.codice;
