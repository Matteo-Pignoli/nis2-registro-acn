-- =============================================================================
-- Registro NIS2 / ACN - test/01_valori_attesi.sql
-- Generato da tools/genera_dati_test.py: risultati attesi calcolati in Python con
-- un'implementazione indipendente della logica delle viste. NON modificare a mano.
-- Liste ordinate per codice (collation "C"), separate da virgola.
-- =============================================================================
CREATE TABLE nis2_test.atteso (
    organizzazione_cf text NOT NULL,
    data_rif          date NOT NULL,
    metrica           text NOT NULL,
    valore            text NOT NULL,
    PRIMARY KEY (organizzazione_cf, data_rif, metrica)
);
INSERT INTO nis2_test.atteso (organizzazione_cf, data_rif, metrica, valore) VALUES
('09900110018', '2025-06-30', 'asset_critici', 'A-AD,A-BKP,A-CRM,A-DBUT,A-DC01,A-DOM01,A-HIST,A-NET01,A-OLD,A-PLC01,A-SCADA,A-SIEM,A-SRV01,A-SW01,A-UPS01'),
('09900110018', '2025-06-30', 'origine_criticita', 'A-AD:DIPENDENZE,A-BKP:DIPENDENZE,A-CRM:DICHIARATA,A-DBUT:DICHIARATA,A-DC01:DICHIARATA,A-DOM01:DICHIARATA,A-HIST:DICHIARATA,A-NET01:DICHIARATA,A-OLD:DICHIARATA,A-PLC01:DICHIARATA,A-SCADA:DICHIARATA,A-SIEM:SERVIZI,A-SRV01:DICHIARATA,A-SW01:DIPENDENZE,A-UPS01:DICHIARATA'),
('09900110018', '2025-06-30', 'servizi_elenco', 'A-S01,A-S02,A-S03,A-S04,A-S05,A-S06,A-S07,A-S09,A-S10'),
('09900110018', '2025-06-30', 'contratti_in_vigore', 'A-C01,A-C02,A-C03,A-C04,A-C05,A-C06,A-C07'),
('09900110018', '2025-06-30', 'punti_contatto', 'DPO:Marino,ORG_AMM:Rossi,PDC:Ferri,RAPPR_LEGALE:Rossi,REF_CSIRT:Neri,RESP_SIC:Neri,SPDC:Verdi,SREF_CSIRT:Verdi'),
('09900110018', '2025-06-30', 'controlli', 'AVVISO:QC04:asset:A-SW01,AVVISO:QC05:contratto:A-C04,AVVISO:QC05:contratto:A-C06,AVVISO:QC06:contratto:A-C05,AVVISO:QC07:servizio:A-S06'),
('09900110018', '2025-06-30', 'risorse_internet', 'A-DOM01,A-IP01'),
('09900110018', '2025-06-30', 'righe_profilo', '42'),
('09900110018', '2026-06-30', 'asset_critici', 'A-AD,A-BKP,A-CRM,A-DBUT,A-DC01,A-DOM01,A-HIST,A-NET01,A-PLC01,A-SCADA,A-SIEM,A-SRV01,A-SW01,A-UPS01'),
('09900110018', '2026-06-30', 'origine_criticita', 'A-AD:DIPENDENZE,A-BKP:DIPENDENZE,A-CRM:DICHIARATA,A-DBUT:DICHIARATA,A-DC01:DICHIARATA,A-DOM01:DICHIARATA,A-HIST:DICHIARATA,A-NET01:DICHIARATA,A-PLC01:DICHIARATA,A-SCADA:DICHIARATA,A-SIEM:SERVIZI,A-SRV01:DICHIARATA,A-SW01:DIPENDENZE,A-UPS01:DICHIARATA'),
('09900110018', '2026-06-30', 'servizi_elenco', 'A-S01,A-S02,A-S03,A-S04,A-S05,A-S06,A-S07,A-S09,A-S10'),
('09900110018', '2026-06-30', 'contratti_in_vigore', 'A-C01,A-C02,A-C03,A-C04,A-C05,A-C06'),
('09900110018', '2026-06-30', 'punti_contatto', 'DPO:Marino,ORG_AMM:Rossi,PDC:Bianchi,RAPPR_LEGALE:Rossi,REF_CSIRT:Neri,RESP_SIC:Neri,SPDC:Verdi,SREF_CSIRT:Verdi'),
('09900110018', '2026-06-30', 'controlli', 'AVVISO:QC04:asset:A-SW01,AVVISO:QC05:contratto:A-C04,AVVISO:QC05:contratto:A-C06,AVVISO:QC06:contratto:A-C05,AVVISO:QC07:servizio:A-S06,AVVISO:QC08:contratto:A-C07'),
('09900110018', '2026-06-30', 'risorse_internet', 'A-DOM01,A-IP01'),
('09900110018', '2026-06-30', 'righe_profilo', '40'),
('09900220023', '2025-06-30', 'asset_critici', 'B-DBCLI,B-DCMI,B-DCRM,B-DOM,B-HR,B-IP,B-NET,B-NOC,B-PORT,B-REPL,B-VIRT'),
('09900220023', '2025-06-30', 'origine_criticita', 'B-DBCLI:DICHIARATA,B-DCMI:DICHIARATA,B-DCRM:DIPENDENZE,B-DOM:DICHIARATA,B-HR:DICHIARATA,B-IP:DICHIARATA,B-NET:DICHIARATA,B-NOC:SERVIZI,B-PORT:DICHIARATA,B-REPL:DIPENDENZE,B-VIRT:DICHIARATA'),
('09900220023', '2025-06-30', 'servizi_elenco', 'B-S01,B-S02,B-S03,B-S04,B-S05,B-S06'),
('09900220023', '2025-06-30', 'contratti_in_vigore', 'B-C01,B-C02,B-C03,B-C04'),
('09900220023', '2025-06-30', 'punti_contatto', 'PDC:Costa,RAPPR_LEGALE:Greco,REF_CSIRT:Fontana,RESP_SIC:Fontana,SPDC:Rizzo'),
('09900220023', '2025-06-30', 'controlli', 'AVVISO:QC07:servizio:B-S05,AVVISO:QC09:incarico'),
('09900220023', '2025-06-30', 'risorse_internet', 'B-DOM,B-IP'),
('09900220023', '2025-06-30', 'righe_profilo', '29'),
('09900220023', '2026-06-30', 'asset_critici', 'B-DBCLI,B-DCMI,B-DCRM,B-DOM,B-HR,B-IP,B-NET,B-NOC,B-PORT,B-REPL,B-VIRT'),
('09900220023', '2026-06-30', 'origine_criticita', 'B-DBCLI:DICHIARATA,B-DCMI:DICHIARATA,B-DCRM:DIPENDENZE,B-DOM:DICHIARATA,B-HR:DICHIARATA,B-IP:DICHIARATA,B-NET:DICHIARATA,B-NOC:SERVIZI,B-PORT:DICHIARATA,B-REPL:DIPENDENZE,B-VIRT:DICHIARATA'),
('09900220023', '2026-06-30', 'servizi_elenco', 'B-S01,B-S02,B-S03,B-S04,B-S05,B-S06'),
('09900220023', '2026-06-30', 'contratti_in_vigore', 'B-C01,B-C02,B-C03,B-C04'),
('09900220023', '2026-06-30', 'punti_contatto', 'PDC:Costa,RAPPR_LEGALE:Greco,REF_CSIRT:Fontana,RESP_SIC:Fontana,SPDC:Rizzo'),
('09900220023', '2026-06-30', 'controlli', 'AVVISO:QC07:servizio:B-S05,AVVISO:QC09:incarico'),
('09900220023', '2026-06-30', 'risorse_internet', 'B-DOM,B-IP'),
('09900220023', '2026-06-30', 'righe_profilo', '29'),
('09900330038', '2025-06-30', 'asset_critici', 'C-CNC,C-ERP,C-MES,C-NAS,C-NET'),
('09900330038', '2025-06-30', 'origine_criticita', 'C-CNC:DICHIARATA,C-ERP:DIPENDENZE,C-MES:DIPENDENZE,C-NAS:DICHIARATA,C-NET:DIPENDENZE'),
('09900330038', '2025-06-30', 'servizi_elenco', 'C-S01,C-S02,C-S03,C-S04'),
('09900330038', '2025-06-30', 'contratti_in_vigore', 'C-C01,C-C02'),
('09900330038', '2025-06-30', 'punti_contatto', 'PDC:Lombardi,RAPPR_LEGALE:Serra'),
('09900330038', '2025-06-30', 'controlli', 'AVVISO:QC05:contratto:C-C02,BLOCCANTE:QC01:ruolo:REF_CSIRT'),
('09900330038', '2025-06-30', 'risorse_internet', 'C-DOM'),
('09900330038', '2025-06-30', 'righe_profilo', '15'),
('09900330038', '2026-06-30', 'asset_critici', 'C-CNC,C-ERP,C-MES,C-NAS,C-NET'),
('09900330038', '2026-06-30', 'origine_criticita', 'C-CNC:DICHIARATA,C-ERP:DIPENDENZE,C-MES:DIPENDENZE,C-NAS:DICHIARATA,C-NET:DIPENDENZE'),
('09900330038', '2026-06-30', 'servizi_elenco', 'C-S01,C-S02,C-S03,C-S04'),
('09900330038', '2026-06-30', 'contratti_in_vigore', 'C-C01,C-C02'),
('09900330038', '2026-06-30', 'punti_contatto', 'PDC:Lombardi,RAPPR_LEGALE:Serra'),
('09900330038', '2026-06-30', 'controlli', 'AVVISO:QC05:contratto:C-C02,BLOCCANTE:QC01:ruolo:REF_CSIRT'),
('09900330038', '2026-06-30', 'risorse_internet', 'C-DOM'),
('09900330038', '2026-06-30', 'righe_profilo', '15');

-- Valori di riferimento usati dai test sui profili
CREATE TABLE nis2_test.parametro (chiave text PRIMARY KEY, valore text NOT NULL);
INSERT INTO nis2_test.parametro (chiave, valore) VALUES
('cf_acquedotto', '09900110018'),
('cf_cloudnova', '09900220023'),
('cf_meccanica', '09900330038'),
('protocollo_2025', 'ACN-NIS-2025-000417');
