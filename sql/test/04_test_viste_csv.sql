-- =============================================================================
-- Registro NIS2 / ACN - test/04_test_viste_csv.sql
-- 1. Confronto tra le viste SQL e i valori attesi calcolati in Python (due
--    implementazioni indipendenti della stessa logica), a due date di riferimento.
-- 2. Formato dei documenti CSV (RFC 4180, neutralizzazione della formula injection).
-- Incluso da esegui_test.sql.
-- =============================================================================

-- Metriche calcolate dalle viste per un'organizzazione alla data di riferimento corrente.
-- Liste ordinate con collation "C" (stesso ordinamento di Python) e separate da virgola.
CREATE FUNCTION nis2_test.metriche(p_org bigint)
RETURNS TABLE (metrica text, valore text)
LANGUAGE sql
STABLE
AS $$
    SELECT 'asset_critici',
           coalesce(string_agg(ac.codice::text, ',' ORDER BY ac.codice::text COLLATE "C"), '')
      FROM nis2.v_asset_critici ac WHERE ac.organizzazione_id = p_org
    UNION ALL
    SELECT 'origine_criticita',
           coalesce(string_agg(ac.codice || ':' || ac.origine_criticita, ','
                               ORDER BY ac.codice::text COLLATE "C"), '')
      FROM nis2.v_asset_critici ac WHERE ac.organizzazione_id = p_org
    UNION ALL
    SELECT 'servizi_elenco',
           coalesce(string_agg(se.codice::text, ',' ORDER BY se.codice::text COLLATE "C"), '')
      FROM nis2.v_servizi_erogati se WHERE se.organizzazione_id = p_org AND se.incluso_elenco_acn
    UNION ALL
    SELECT 'contratti_in_vigore',
           coalesce(string_agg(dt.contratto_codice::text, ',' ORDER BY dt.contratto_codice::text COLLATE "C"), '')
      FROM nis2.v_dipendenze_terze_parti dt WHERE dt.organizzazione_id = p_org
    UNION ALL
    SELECT 'punti_contatto',
           coalesce(string_agg(pc.ruolo_codice || ':' || pc.cognome, ','
                               ORDER BY (pc.ruolo_codice || ':' || pc.cognome) COLLATE "C"), '')
      FROM nis2.v_punti_contatto pc WHERE pc.organizzazione_id = p_org
    UNION ALL
    -- per QC09 l'oggetto contiene l'id dell'incarico, non noto al generatore: si normalizza
    SELECT 'controlli',
           coalesce(string_agg(x.voce, ',' ORDER BY x.voce COLLATE "C"), '')
      FROM (SELECT q.gravita || ':' || q.codice_controllo || ':'
                   || regexp_replace(q.oggetto, '^incarico:[0-9]+$', 'incarico') AS voce
              FROM nis2.v_controlli_qualita q
             WHERE q.organizzazione_id = p_org) AS x
    UNION ALL
    SELECT 'risorse_internet',
           coalesce(string_agg(ri.codice::text, ',' ORDER BY ri.codice::text COLLATE "C"), '')
      FROM nis2.v_risorse_internet ri WHERE ri.organizzazione_id = p_org
    UNION ALL
    SELECT 'righe_profilo', count(*)::text
      FROM nis2.v_profilo_acn_righe r WHERE r.organizzazione_id = p_org;
$$;

-- 1. Confronto con i valori attesi, per ciascuna data di riferimento ---------------------
DO $$
DECLARE
    v_rif date;
BEGIN
    FOR v_rif IN SELECT DISTINCT data_rif FROM nis2_test.atteso ORDER BY 1 LOOP
        PERFORM set_config('nis2.data_riferimento', to_char(v_rif, 'YYYY-MM-DD'), true);

        INSERT INTO nis2_test.esito (gruppo, test, superato, dettaglio)
        SELECT 'viste',
               format('%s %s %s', o.denominazione, to_char(v_rif, 'DD/MM/YYYY'), a.metrica),
               m.valore IS NOT DISTINCT FROM a.valore,
               format('atteso [%s] ottenuto [%s]', a.valore, m.valore)
          FROM nis2_test.atteso a
          JOIN nis2.organizzazione o ON o.codice_fiscale = a.organizzazione_cf
          LEFT JOIN LATERAL nis2_test.metriche(o.id) m ON m.metrica = a.metrica
         WHERE a.data_rif = v_rif
         ORDER BY o.denominazione, a.metrica;
    END LOOP;
    PERFORM set_config('nis2.data_riferimento', '2026-06-30', true);
END;
$$;

-- Casi significativi, esplicitati per leggibilità ------------------------------------
SELECT nis2_test.verifica('viste', 'Switch di core critico per eredità dallo SCADA',
       (SELECT criticita_effettiva = 4 AND criticita_dichiarata = 2 AND origine_criticita = 'DIPENDENZE'
          FROM nis2.v_asset_critici WHERE codice = 'A-SW01'));

SELECT nis2_test.verifica('viste', 'Logistica: categoria pre-assegnata BASSO (ALL1) e MINIMO (ALL2)',
       (SELECT bool_and(CASE modello WHEN 'ALL1' THEN categoria_preassegnata_codice = 'BASSO'
                                     WHEN 'ALL2' THEN categoria_preassegnata_codice = 'MINIMO' END)
          FROM nis2.v_servizi_erogati WHERE macro_area_codice = 'MA07'));

SELECT nis2_test.verifica('viste', 'Servizio del Perimetro escluso dall''elenco ACN',
       (SELECT NOT incluso_elenco_acn FROM nis2.v_servizi_erogati WHERE codice = 'A-S08'));

SELECT nis2_test.verifica('viste', 'Fornitore SaaS con dati negli USA segnalato come extra SEE',
       (SELECT dati_extra_see FROM nis2.v_dipendenze_terze_parti WHERE contratto_codice = 'A-C05'));

SELECT nis2_test.verifica('viste', 'Rete MPLS: servizi impattati dal fornitore di connettività',
       (SELECT servizi_impattati = 'A-S01, A-S02, A-S03'
          FROM nis2.v_dipendenze_terze_parti WHERE contratto_codice = 'A-C02'),
       (SELECT servizi_impattati FROM nis2.v_dipendenze_terze_parti WHERE contratto_codice = 'A-C02'));

-- 2. Documenti CSV ------------------------------------------------------------------
SELECT nis2_test.verifica('csv', 'Campo con separatore racchiuso tra doppi apici',
       nis2.fn_csv_campo('a;b') = '"a;b"');
SELECT nis2_test.verifica('csv', 'Doppi apici interni raddoppiati',
       nis2.fn_csv_campo('dice "ciao"') = '"dice ""ciao"""');
SELECT nis2_test.verifica('csv', 'Valore NULL come campo vuoto',
       nis2.fn_csv_campo(NULL) = '');
SELECT nis2_test.verifica('csv', 'A capo interno racchiuso tra doppi apici',
       nis2.fn_csv_campo('riga1' || chr(10) || 'riga2') = '"riga1' || chr(10) || 'riga2"');
SELECT nis2_test.verifica('csv', 'Formula neutralizzata con apice iniziale',
       nis2.fn_csv_campo('=SOMMA(A1:A9)') = '''=SOMMA(A1:A9)');
SELECT nis2_test.verifica('csv', 'Comando neutralizzato (+cmd)',
       nis2.fn_csv_campo('+cmd|calc') = '''+cmd|calc');
SELECT nis2_test.verifica('csv', 'Numero di telefono internazionale lasciato invariato',
       nis2.fn_csv_campo('+39 06 1234567') = '+39 06 1234567');
SELECT nis2_test.verifica('csv', 'Separatore configurabile (virgola)',
       nis2.fn_csv_campo('a,b', ',') = '"a,b"' AND nis2.fn_csv_campo('a;b', ',') = 'a;b');

SELECT nis2_test.verifica('csv', 'Intestazione del profilo ACN',
       split_part(nis2.fn_profilo_acn_csv(nis2_test.org('acquedotto')), E'\r\n', 1) =
       'sezione;progressivo;codice;denominazione;descrizione;macro_area;categoria_preassegnata;'
       || 'categoria_attribuita;motivazione_scostamento;tipologia;criticita;responsabile;email;telefono;'
       || 'terza_parte;identificativo_fiscale;paese;data_inizio;data_fine;note');

SELECT nis2_test.verifica('csv', 'Righe del CSV = voci del profilo + intestazione',
       array_length(string_to_array(rtrim(nis2.fn_profilo_acn_csv(o.id), E'\r\n'), E'\r\n'), 1)
       = (SELECT count(*) FROM nis2.v_profilo_acn_righe r WHERE r.organizzazione_id = o.id) + 1,
       o.denominazione)
  FROM nis2.organizzazione o;

SELECT nis2_test.verifica('csv', 'Note con separatore interno correttamente racchiuse',
       strpos(nis2.fn_profilo_acn_csv(nis2_test.org('acquedotto')),
              '"Settori: Acqua potabile (principale), Acque reflue; Modello di categorizzazione: ALL1"') > 0);

SELECT nis2_test.verifica('csv', 'Nessun riferimento al servizio del Perimetro nel profilo',
       strpos(nis2.fn_profilo_acn_csv(nis2_test.org('acquedotto')), 'A-S08') = 0
       AND strpos(nis2.fn_profilo_acn_csv(nis2_test.org('acquedotto')), 'impianto strategico') = 0);

SELECT nis2_test.verifica('csv', 'Elenco categorizzato: intestazioni del modello ACN e numero di righe',
       split_part(csv, E'\r\n', 1) = 'Macro-area;Denominazione;Descrizione;Categoria di rilevanza pre-assegnata;'
                                     || 'Categoria di rilevanza attribuita;Motivazione dello scostamento'
       AND array_length(string_to_array(rtrim(csv, E'\r\n'), E'\r\n'), 1)
           = (SELECT count(*) FROM nis2.v_servizi_erogati
               WHERE organizzazione_id = nis2_test.org('acquedotto') AND incluso_elenco_acn) + 1)
  FROM (SELECT nis2.fn_elenco_categorizzato_csv(nis2_test.org('acquedotto')) AS csv) AS t;

SELECT nis2_test.verifica('csv', 'Aggiornamento annuale: solo anagrafica, contatti e risorse Internet',
       strpos(csv, E'\r\nSERVIZIO;') = 0
       AND strpos(csv, E'\r\nASSET_CRITICO;') = 0
       AND strpos(csv, E'\r\nRISORSA_INTERNET;') > 0
       AND strpos(csv, E'\r\nPUNTO_CONTATTO;') > 0)
  FROM (SELECT nis2.fn_profilo_acn_csv(nis2_test.org('acquedotto'), ';',
                                       nis2.fn_sezioni_comunicazione('AGGIORNAMENTO_ANNUALE')) AS csv) AS t;

SELECT nis2_test.verifica('csv', 'Codice fiscale esportato solo per punto di contatto e sostituto',
       NOT EXISTS (SELECT 1 FROM nis2.v_profilo_acn_righe
                    WHERE sezione = 'PUNTO_CONTATTO'
                      AND codice NOT IN ('PDC', 'SPDC')
                      AND identificativo_fiscale IS NOT NULL));
