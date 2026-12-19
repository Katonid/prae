-- phpMyAdmin SQL Dump
-- version 5.2.2
-- https://www.phpmyadmin.net/
--
-- Host: localhost
-- Erstellungszeit: 19. Dez 2026 um 18:02
-- Server-Version: 10.11.11-MariaDB
-- PHP-Version: 8.2.36

SET SQL_MODE = "NO_AUTO_VALUE_ON_ZERO";
START TRANSACTION;
SET time_zone = "+00:00";


/*!40101 SET @OLD_CHARACTER_SET_CLIENT=@@CHARACTER_SET_CLIENT */;
/*!40101 SET @OLD_CHARACTER_SET_RESULTS=@@CHARACTER_SET_RESULTS */;
/*!40101 SET @OLD_COLLATION_CONNECTION=@@COLLATION_CONNECTION */;
/*!40101 SET NAMES utf8mb4 */;

--
-- Datenbank: `kermel`
--

-- --------------------------------------------------------

--
-- Tabellenstruktur für Tabelle `tbl_abbuchung`
--

CREATE TABLE `tbl_abbuchung` (
  `inhaber_name` varchar(100) NOT NULL DEFAULT '',
  `inhaber_vorname` varchar(100) NOT NULL DEFAULT '',
  `iban` varchar(22) NOT NULL DEFAULT '',
  `bic` varchar(20) NOT NULL DEFAULT '',
  `mandat` varchar(35) NOT NULL DEFAULT '',
  `ausgestellt` varchar(10) NOT NULL DEFAULT '',
  `erstlastschrift` varchar(5) NOT NULL DEFAULT '',
  `summe` decimal(10,2) NOT NULL DEFAULT 0.00,
  `timestamp` timestamp NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_german2_ci;

-- --------------------------------------------------------

--
-- Tabellenstruktur für Tabelle `tbl_arbeitsstunden`
--

CREATE TABLE `tbl_arbeitsstunden` (
  `id` int(6) NOT NULL,
  `datum` date DEFAULT NULL,
  `von_uhrzeit` time DEFAULT NULL,
  `bis_uhrzeit` time DEFAULT NULL,
  `mitgliedsnr` varchar(4) NOT NULL,
  `objekt` varchar(30) DEFAULT '',
  `taetigkeit` varchar(250) DEFAULT '',
  `stunden` decimal(10,2) NOT NULL,
  `timestamp` timestamp NOT NULL DEFAULT current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_german2_ci;

-- --------------------------------------------------------

--
-- Tabellenstruktur für Tabelle `tbl_arbeitsstunden_abrechnung`
--

CREATE TABLE `tbl_arbeitsstunden_abrechnung` (
  `mitgliedsnr` varchar(4) CHARACTER SET utf8mb3 COLLATE utf8mb3_german2_ci NOT NULL DEFAULT '',
  `mandat` varchar(35) CHARACTER SET utf8mb3 COLLATE utf8mb3_german2_ci NOT NULL DEFAULT '',
  `arbeitspflicht` varchar(5) CHARACTER SET utf8mb3 COLLATE utf8mb3_german2_ci NOT NULL DEFAULT 'ja',
  `soll` decimal(10,2) NOT NULL DEFAULT 6.00,
  `stunden` decimal(10,2) NOT NULL DEFAULT 0.00,
  `uebertrag` decimal(10,2) NOT NULL DEFAULT 0.00,
  `differenz` decimal(10,2) NOT NULL DEFAULT 0.00,
  `summe` decimal(10,2) NOT NULL DEFAULT 0.00
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_german2_ci;

-- --------------------------------------------------------

--
-- Tabellenstruktur für Tabelle `tbl_beitraege`
--

CREATE TABLE `tbl_beitraege` (
  `mitgliedsnr` varchar(4) NOT NULL,
  `beitrag` decimal(10,2) NOT NULL,
  `schliessfach` decimal(10,2) NOT NULL,
  `liegenfach` decimal(10,2) NOT NULL,
  `torsender` decimal(10,2) NOT NULL,
  `summe` decimal(10,2) NOT NULL,
  `timestamp` timestamp NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_german2_ci;

-- --------------------------------------------------------

--
-- Tabellenstruktur für Tabelle `tbl_feuerloescher`
--

CREATE TABLE `tbl_feuerloescher` (
  `datum` date DEFAULT '0000-00-00',
  `mitgliedsnr` varchar(4) NOT NULL,
  `platznr` varchar(10) NOT NULL,
  `terasse` varchar(10) NOT NULL,
  `sort` int(4) DEFAULT NULL,
  `feuerloescher` varchar(4) NOT NULL DEFAULT 'ja',
  `fl_pruefung` varchar(4) NOT NULL DEFAULT 'nein',
  `timestamp` timestamp NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_german2_ci;

-- --------------------------------------------------------

--
-- Tabellenstruktur für Tabelle `tbl_feuerloescher_alt`
--

CREATE TABLE `tbl_feuerloescher_alt` (
  `datum` date DEFAULT '0000-00-00',
  `mitgliedsnr` varchar(4) NOT NULL,
  `platznr` varchar(10) NOT NULL,
  `terasse` varchar(10) NOT NULL,
  `sort` int(4) DEFAULT NULL,
  `feuerloescher` varchar(4) NOT NULL DEFAULT 'ja',
  `fl_pruefung` varchar(4) NOT NULL DEFAULT 'nein',
  `timestamp` timestamp NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_german2_ci;

-- --------------------------------------------------------

--
-- Tabellenstruktur für Tabelle `tbl_gaeste`
--

CREATE TABLE `tbl_gaeste` (
  `id` int(11) NOT NULL,
  `anrede` varchar(30) DEFAULT NULL,
  `name` varchar(100) NOT NULL,
  `vorname` varchar(100) NOT NULL,
  `adresse` varchar(100) DEFAULT NULL,
  `plz` varchar(5) DEFAULT NULL,
  `ort` varchar(100) DEFAULT NULL,
  `telefon` varchar(20) DEFAULT NULL,
  `mobil` varchar(20) DEFAULT NULL,
  `email` varchar(100) DEFAULT NULL,
  `ausweisnr` varchar(30) DEFAULT NULL,
  `kfzkennzeichen` varchar(30) DEFAULT NULL,
  `verband` varchar(20) DEFAULT NULL,
  `mitgliedsnr` varchar(20) DEFAULT NULL,
  `personen` varchar(15) DEFAULT NULL,
  `anzahl` int(3) DEFAULT NULL,
  `erstbesuch` varchar(5) NOT NULL DEFAULT 'ja',
  `objekt` varchar(20) DEFAULT NULL,
  `ankunft` date DEFAULT NULL,
  `abreise` date DEFAULT NULL,
  `anzahl_tage` int(2) DEFAULT 0,
  `status` varchar(20) DEFAULT NULL,
  `faktor` int(11) NOT NULL DEFAULT 0,
  `tagesgebuehr` decimal(10,2) DEFAULT 0.00,
  `rabatt` int(4) DEFAULT NULL,
  `summe` decimal(10,2) DEFAULT 0.00,
  `bezahlt` varchar(5) NOT NULL,
  `token` varchar(10) DEFAULT NULL,
  `guthaben` decimal(10,2) DEFAULT NULL,
  `bemerkungen` text DEFAULT NULL,
  `timestamp` timestamp NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_german2_ci;

-- --------------------------------------------------------

--
-- Tabellenstruktur für Tabelle `tbl_gaspruefung`
--

CREATE TABLE `tbl_gaspruefung` (
  `datum` date DEFAULT '0000-00-00',
  `mitgliedsnr` varchar(4) NOT NULL,
  `platznr` varchar(10) NOT NULL,
  `terasse` varchar(10) NOT NULL,
  `sort` int(4) DEFAULT NULL,
  `gasgeraet` varchar(4) NOT NULL DEFAULT 'ja',
  `gas_pruefung` varchar(4) NOT NULL DEFAULT 'nein',
  `timestamp` timestamp NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_german2_ci;

-- --------------------------------------------------------

--
-- Tabellenstruktur für Tabelle `tbl_geburtstage`
--

CREATE TABLE `tbl_geburtstage` (
  `ehrung` varchar(20) NOT NULL DEFAULT '',
  `mitgliedsnr` varchar(4) NOT NULL,
  `anrede` varchar(30) DEFAULT '',
  `briefanrede` varchar(50) DEFAULT '',
  `name` varchar(100) DEFAULT '',
  `vorname` varchar(100) DEFAULT '',
  `geburtstag` varchar(10) DEFAULT '',
  `adresse` varchar(100) DEFAULT '',
  `plz` varchar(5) DEFAULT '',
  `ort` varchar(100) DEFAULT '',
  `telefon` varchar(20) DEFAULT '',
  `mobil` varchar(20) DEFAULT '',
  `email` varchar(100) DEFAULT '',
  `eintritt` varchar(10) DEFAULT '',
  `monat` int(2) NOT NULL,
  `tag` int(2) NOT NULL,
  `timestamp` timestamp NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_german2_ci;

-- --------------------------------------------------------

--
-- Tabellenstruktur für Tabelle `tbl_guthaben`
--

CREATE TABLE `tbl_guthaben` (
  `token` varchar(10) DEFAULT '',
  `guthaben` decimal(10,2) NOT NULL DEFAULT 0.00,
  `name` varchar(100) DEFAULT '',
  `vorname` varchar(100) DEFAULT '',
  `status` varchar(20) DEFAULT '',
  `snapshot` decimal(10,2) NOT NULL DEFAULT 0.00,
  `timestamp` timestamp NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_german2_ci;

-- --------------------------------------------------------

--
-- Tabellenstruktur für Tabelle `tbl_guthaben_gesperrt`
--

CREATE TABLE `tbl_guthaben_gesperrt` (
  `token` varchar(10) DEFAULT '',
  `guthaben` decimal(10,2) NOT NULL DEFAULT 0.00,
  `name` varchar(100) DEFAULT '',
  `vorname` varchar(100) DEFAULT '',
  `status` varchar(20) DEFAULT '',
  `snapshot` decimal(10,2) NOT NULL DEFAULT 0.00,
  `timestamp` timestamp NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_german2_ci;

-- --------------------------------------------------------

--
-- Tabellenstruktur für Tabelle `tbl_guthaben__2019`
--

CREATE TABLE `tbl_guthaben__2019` (
  `token` varchar(10) DEFAULT NULL,
  `guthaben` decimal(10,2) NOT NULL DEFAULT 0.00,
  `name` varchar(100) DEFAULT NULL,
  `vorname` varchar(100) DEFAULT NULL,
  `status` varchar(20) DEFAULT NULL,
  `timestamp` timestamp NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_german2_ci;

-- --------------------------------------------------------

--
-- Tabellenstruktur für Tabelle `tbl_lieferanten`
--

CREATE TABLE `tbl_lieferanten` (
  `lieferantnr` int(4) NOT NULL,
  `firma_1` varchar(80) NOT NULL,
  `firma_2` varchar(80) DEFAULT NULL,
  `firma_3` varchar(80) DEFAULT NULL,
  `anrede` varchar(30) DEFAULT NULL,
  `briefanrede` varchar(50) DEFAULT NULL,
  `name` varchar(100) DEFAULT NULL,
  `vorname` varchar(100) DEFAULT NULL,
  `funktion` varchar(30) DEFAULT NULL,
  `adresse` varchar(100) DEFAULT NULL,
  `plz` varchar(5) DEFAULT NULL,
  `ort` varchar(100) DEFAULT NULL,
  `plz_pf` varchar(5) DEFAULT NULL,
  `postfach` varchar(20) DEFAULT NULL,
  `telefon_1` varchar(20) DEFAULT NULL,
  `telefon_2` varchar(20) DEFAULT NULL,
  `telefax` varchar(20) DEFAULT NULL,
  `mobil` varchar(20) DEFAULT NULL,
  `email` varchar(100) DEFAULT NULL,
  `website` varchar(80) DEFAULT NULL,
  `ustidnr` varchar(15) DEFAULT NULL,
  `iban` varchar(22) CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci DEFAULT NULL,
  `bic` varchar(11) CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci DEFAULT NULL,
  `inhaber_name` varchar(100) DEFAULT NULL,
  `inhaber_vorname` varchar(100) DEFAULT NULL,
  `geldinstitut` varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci DEFAULT NULL,
  `ort_geldinstitut` varchar(50) CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci DEFAULT NULL,
  `timestamp` timestamp NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp(),
  `bemerkungen` text DEFAULT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_german2_ci;

-- --------------------------------------------------------

--
-- Tabellenstruktur für Tabelle `tbl_lieferanten_suche`
--

CREATE TABLE `tbl_lieferanten_suche` (
  `id` int(6) NOT NULL,
  `lieferantnr` int(4) NOT NULL,
  `lief_suchwort` varchar(50) NOT NULL,
  `timestamp` timestamp NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_german2_ci;

-- --------------------------------------------------------

--
-- Tabellenstruktur für Tabelle `tbl_liegenfaecher`
--

CREATE TABLE `tbl_liegenfaecher` (
  `huette` varchar(8) NOT NULL,
  `lfachnr` int(3) NOT NULL,
  `belegung` varchar(10) NOT NULL DEFAULT 'frei',
  `mitgliedsnr` varchar(4) DEFAULT NULL,
  `kuendigung` varchar(10) DEFAULT NULL,
  `timestamp` timestamp NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_german2_ci;

-- --------------------------------------------------------

--
-- Tabellenstruktur für Tabelle `tbl_mieten_summen`
--

CREATE TABLE `tbl_mieten_summen` (
  `mitgliedsnr` varchar(4) NOT NULL DEFAULT '',
  `summe` decimal(10,2) NOT NULL DEFAULT 0.00,
  `timestamp` timestamp NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_german2_ci;

-- --------------------------------------------------------

--
-- Tabellenstruktur für Tabelle `tbl_mitglieder`
--

CREATE TABLE `tbl_mitglieder` (
  `mitgliedsnr` varchar(4) NOT NULL,
  `token` varchar(10) DEFAULT '',
  `anrede` varchar(30) DEFAULT '',
  `briefanrede` varchar(50) DEFAULT '',
  `name` varchar(100) DEFAULT '',
  `vorname` varchar(100) DEFAULT '',
  `geburtstag` date DEFAULT NULL,
  `adresse` varchar(100) DEFAULT '',
  `plz` varchar(5) DEFAULT '',
  `ort` varchar(100) DEFAULT '',
  `telefon` varchar(20) DEFAULT '',
  `mobil` varchar(20) DEFAULT '',
  `email` varchar(100) DEFAULT '',
  `personenstand` varchar(30) DEFAULT '',
  `beruf` varchar(50) DEFAULT '',
  `status` varchar(50) DEFAULT 'Mitglied',
  `arbeitspflicht` varchar(5) DEFAULT 'ja',
  `soll` decimal(10,2) DEFAULT 6.00,
  `partner_name` varchar(100) DEFAULT '',
  `partner_vorname` varchar(100) DEFAULT '',
  `eintritt` varchar(10) DEFAULT '',
  `austritt` varchar(10) DEFAULT '',
  `pacht` varchar(4) DEFAULT 'nein',
  `bild` varchar(50) DEFAULT 'standard.jpg',
  `iban` varchar(22) CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci DEFAULT '',
  `bic` varchar(20) DEFAULT '',
  `inhaber_name` varchar(100) DEFAULT '',
  `inhaber_vorname` varchar(100) DEFAULT '',
  `mandat` varchar(35) DEFAULT '',
  `ausgestellt` varchar(10) DEFAULT '',
  `erstlastschrift` varchar(5) DEFAULT '''ja''',
  `bemerkungen` text DEFAULT NULL,
  `timestamp` timestamp NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_german2_ci;

-- --------------------------------------------------------

--
-- Tabellenstruktur für Tabelle `tbl_mitglieder_ehemalig`
--

CREATE TABLE `tbl_mitglieder_ehemalig` (
  `mitgliedsnr` varchar(4) NOT NULL,
  `token` varchar(10) DEFAULT NULL,
  `anrede` varchar(30) DEFAULT NULL,
  `briefanrede` varchar(50) DEFAULT NULL,
  `name` varchar(100) DEFAULT NULL,
  `vorname` varchar(100) DEFAULT NULL,
  `geburtstag` date DEFAULT NULL,
  `adresse` varchar(100) DEFAULT NULL,
  `plz` varchar(5) DEFAULT NULL,
  `ort` varchar(100) DEFAULT NULL,
  `telefon` varchar(20) DEFAULT NULL,
  `mobil` varchar(20) DEFAULT NULL,
  `email` varchar(100) DEFAULT NULL,
  `personenstand` varchar(30) DEFAULT NULL,
  `beruf` varchar(50) DEFAULT NULL,
  `status` varchar(50) DEFAULT 'Mitglied',
  `arbeitspflicht` varchar(5) DEFAULT 'ja',
  `soll` varchar(8) DEFAULT '06:00:00',
  `partner_name` varchar(100) DEFAULT NULL,
  `partner_vorname` varchar(100) DEFAULT NULL,
  `eintritt` varchar(10) DEFAULT NULL,
  `austritt` varchar(10) DEFAULT NULL,
  `pacht` varchar(4) DEFAULT 'nein',
  `bild` varchar(50) DEFAULT 'standard.jpg',
  `iban` varchar(22) CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci DEFAULT NULL,
  `bic` varchar(20) DEFAULT NULL,
  `inhaber_name` varchar(100) DEFAULT NULL,
  `inhaber_vorname` varchar(100) DEFAULT NULL,
  `mandat` varchar(35) DEFAULT NULL,
  `ausgestellt` varchar(10) DEFAULT NULL,
  `erstlastschrift` varchar(5) DEFAULT NULL,
  `bemerkungen` text DEFAULT NULL,
  `timestamp` timestamp NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_german2_ci;

-- --------------------------------------------------------

--
-- Tabellenstruktur für Tabelle `tbl_mitglieder_iban`
--

CREATE TABLE `tbl_mitglieder_iban` (
  `mitgliedsnr` varchar(4) NOT NULL,
  `token` varchar(10) DEFAULT NULL,
  `anrede` varchar(30) DEFAULT NULL,
  `briefanrede` varchar(50) DEFAULT NULL,
  `name` varchar(100) DEFAULT NULL,
  `vorname` varchar(100) DEFAULT NULL,
  `geburtstag` date DEFAULT NULL,
  `adresse` varchar(100) DEFAULT NULL,
  `plz` varchar(5) DEFAULT NULL,
  `ort` varchar(100) DEFAULT NULL,
  `telefon` varchar(20) DEFAULT NULL,
  `mobil` varchar(20) DEFAULT NULL,
  `email` varchar(100) DEFAULT NULL,
  `personenstand` varchar(30) DEFAULT NULL,
  `beruf` varchar(50) DEFAULT NULL,
  `status` varchar(50) DEFAULT 'Mitglied',
  `arbeitspflicht` varchar(5) DEFAULT 'ja',
  `soll` decimal(10,2) DEFAULT 6.00,
  `partner_name` varchar(100) DEFAULT NULL,
  `partner_vorname` varchar(100) DEFAULT NULL,
  `eintritt` varchar(10) DEFAULT NULL,
  `austritt` varchar(10) DEFAULT NULL,
  `pacht` varchar(4) DEFAULT 'nein',
  `bild` varchar(50) DEFAULT 'standard.jpg',
  `iban` varchar(22) CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci DEFAULT NULL,
  `bic` varchar(20) DEFAULT NULL,
  `inhaber_name` varchar(100) DEFAULT NULL,
  `inhaber_vorname` varchar(100) DEFAULT NULL,
  `mandat` varchar(35) DEFAULT NULL,
  `ausgestellt` varchar(10) DEFAULT NULL,
  `erstlastschrift` varchar(5) DEFAULT '''ja''',
  `bemerkungen` text DEFAULT NULL,
  `timestamp` timestamp NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_german2_ci;

-- --------------------------------------------------------

--
-- Tabellenstruktur für Tabelle `tbl_pacht`
--

CREATE TABLE `tbl_pacht` (
  `mitgliedsnr` varchar(4) NOT NULL,
  `objekt_1` varchar(20) NOT NULL,
  `platznr_1` varchar(10) NOT NULL,
  `pacht_1` decimal(10,2) NOT NULL DEFAULT 0.00,
  `faktor_1` decimal(10,4) NOT NULL,
  `monate_1` int(2) NOT NULL,
  `summe_1` decimal(10,2) NOT NULL DEFAULT 0.00,
  `objekt_2` varchar(20) NOT NULL,
  `platznr_2` varchar(10) NOT NULL,
  `pacht_2` decimal(10,2) NOT NULL DEFAULT 0.00,
  `faktor_2` decimal(10,4) NOT NULL DEFAULT 0.0000,
  `monate_2` int(2) NOT NULL,
  `summe_2` decimal(10,2) NOT NULL DEFAULT 0.00,
  `objekt_3` varchar(20) NOT NULL,
  `platznr_3` varchar(10) NOT NULL,
  `pacht_3` decimal(10,2) NOT NULL DEFAULT 0.00,
  `faktor_3` decimal(10,4) NOT NULL DEFAULT 0.0000,
  `monate_3` int(2) NOT NULL,
  `summe_3` decimal(10,2) NOT NULL DEFAULT 0.00,
  `objekt_4` varchar(20) NOT NULL,
  `platznr_4` varchar(10) NOT NULL,
  `pacht_4` decimal(10,2) NOT NULL DEFAULT 0.00,
  `faktor_4` decimal(10,4) NOT NULL DEFAULT 0.0000,
  `monate_4` int(2) NOT NULL,
  `summe_4` decimal(10,2) NOT NULL DEFAULT 0.00,
  `gesamt` decimal(10,2) NOT NULL DEFAULT 0.00,
  `timestamp` timestamp NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_german2_ci;

-- --------------------------------------------------------

--
-- Tabellenstruktur für Tabelle `tbl_produkte`
--

CREATE TABLE `tbl_produkte` (
  `sort` varchar(4) DEFAULT NULL,
  `produktnr` varchar(20) NOT NULL,
  `produkt` varchar(50) NOT NULL,
  `preis` decimal(10,2) NOT NULL,
  `bild` varchar(15) DEFAULT NULL,
  `timestamp` timestamp NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_german2_ci;

-- --------------------------------------------------------

--
-- Tabellenstruktur für Tabelle `tbl_schliessfaecher`
--

CREATE TABLE `tbl_schliessfaecher` (
  `sfachnr` int(3) NOT NULL,
  `schluesselnr` varchar(15) DEFAULT '',
  `belegung` varchar(10) NOT NULL DEFAULT 'frei',
  `mitgliedsnr` varchar(4) DEFAULT '',
  `kuendigung` varchar(10) DEFAULT '',
  `timestamp` timestamp NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_german2_ci;

-- --------------------------------------------------------

--
-- Tabellenstruktur für Tabelle `tbl_stellplaetze`
--

CREATE TABLE `tbl_stellplaetze` (
  `platznr` varchar(10) NOT NULL,
  `terasse` varchar(10) NOT NULL,
  `stand` varchar(10) DEFAULT NULL,
  `objekt` varchar(20) NOT NULL DEFAULT 'Stellplatz',
  `eignung` varchar(50) DEFAULT NULL,
  `belegung` varchar(10) DEFAULT 'belegt',
  `mitgliedsnr` varchar(4) DEFAULT '0000',
  `jahrespacht` decimal(10,2) DEFAULT 342.50,
  `anteil_pacht` decimal(10,4) NOT NULL DEFAULT 1.0000,
  `anteil_monate` int(2) NOT NULL DEFAULT 12,
  `lagebild` varchar(20) DEFAULT NULL,
  `sort` int(3) DEFAULT NULL,
  `bemerkung` varchar(150) DEFAULT NULL,
  `timestamp` timestamp NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_german2_ci;

-- --------------------------------------------------------

--
-- Tabellenstruktur für Tabelle `tbl_stromverbrauch`
--

CREATE TABLE `tbl_stromverbrauch` (
  `mitgliedsnr` varchar(4) NOT NULL DEFAULT '',
  `platznr_1` varchar(10) NOT NULL DEFAULT '',
  `zaehler_neu_1` int(5) NOT NULL DEFAULT 0,
  `zaehler_alt_1` int(5) NOT NULL DEFAULT 0,
  `kwh_1` int(5) NOT NULL DEFAULT 0,
  `faktor_1` decimal(10,2) NOT NULL DEFAULT 1.00,
  `betrag_1` decimal(10,2) NOT NULL DEFAULT 0.00,
  `platznr_2` varchar(10) NOT NULL DEFAULT '',
  `zaehler_neu_2` int(5) NOT NULL DEFAULT 0,
  `zaehler_alt_2` int(5) NOT NULL DEFAULT 0,
  `kwh_2` int(5) NOT NULL DEFAULT 0,
  `faktor_2` decimal(10,2) NOT NULL DEFAULT 1.00,
  `betrag_2` decimal(10,2) NOT NULL DEFAULT 0.00,
  `platznr_3` varchar(10) NOT NULL DEFAULT '',
  `zaehler_neu_3` int(5) NOT NULL DEFAULT 0,
  `zaehler_alt_3` int(5) NOT NULL DEFAULT 0,
  `kwh_3` int(5) NOT NULL DEFAULT 0,
  `faktor_3` decimal(10,2) NOT NULL DEFAULT 1.00,
  `betrag_3` decimal(10,2) NOT NULL DEFAULT 0.00,
  `platznr_4` varchar(10) NOT NULL DEFAULT '',
  `zaehler_neu_4` int(5) NOT NULL DEFAULT 0,
  `zaehler_alt_4` int(5) NOT NULL DEFAULT 0,
  `kwh_4` int(5) NOT NULL DEFAULT 0,
  `faktor_4` decimal(10,2) NOT NULL DEFAULT 1.00,
  `betrag_4` decimal(10,2) NOT NULL DEFAULT 0.00,
  `gesamt` decimal(10,2) NOT NULL DEFAULT 0.00
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_german2_ci;

-- --------------------------------------------------------

--
-- Tabellenstruktur für Tabelle `tbl_stromverbrauch_alt`
--

CREATE TABLE `tbl_stromverbrauch_alt` (
  `mitgliedsnr` varchar(4) NOT NULL DEFAULT '',
  `platznr_1` varchar(10) NOT NULL DEFAULT '',
  `zaehler_neu_1` int(5) NOT NULL DEFAULT 0,
  `zaehler_alt_1` int(5) NOT NULL DEFAULT 0,
  `kwh_1` int(5) NOT NULL DEFAULT 0,
  `faktor_1` decimal(10,2) NOT NULL DEFAULT 1.00,
  `betrag_1` decimal(10,2) NOT NULL DEFAULT 0.00,
  `platznr_2` varchar(10) NOT NULL DEFAULT '',
  `zaehler_neu_2` int(5) NOT NULL DEFAULT 0,
  `zaehler_alt_2` int(5) NOT NULL DEFAULT 0,
  `kwh_2` int(5) NOT NULL DEFAULT 0,
  `faktor_2` decimal(10,2) NOT NULL DEFAULT 1.00,
  `betrag_2` decimal(10,2) NOT NULL DEFAULT 0.00,
  `platznr_3` varchar(10) NOT NULL DEFAULT '',
  `zaehler_neu_3` int(5) NOT NULL DEFAULT 0,
  `zaehler_alt_3` int(5) NOT NULL DEFAULT 0,
  `kwh_3` int(5) NOT NULL DEFAULT 0,
  `faktor_3` decimal(10,2) NOT NULL DEFAULT 1.00,
  `betrag_3` decimal(10,2) NOT NULL DEFAULT 0.00,
  `platznr_4` varchar(10) NOT NULL DEFAULT '',
  `zaehler_neu_4` int(5) NOT NULL DEFAULT 0,
  `zaehler_alt_4` int(5) NOT NULL DEFAULT 0,
  `kwh_4` int(5) NOT NULL DEFAULT 0,
  `faktor_4` decimal(10,2) NOT NULL DEFAULT 1.00,
  `betrag_4` decimal(10,2) NOT NULL DEFAULT 0.00,
  `gesamt` decimal(10,2) NOT NULL DEFAULT 0.00
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_german2_ci;

-- --------------------------------------------------------

--
-- Tabellenstruktur für Tabelle `tbl_stromzaehler`
--

CREATE TABLE `tbl_stromzaehler` (
  `platznr` varchar(10) CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci NOT NULL,
  `mitgliedsnr` varchar(4) NOT NULL DEFAULT '',
  `zaehlernr` varchar(10) NOT NULL DEFAULT '',
  `faktor` decimal(10,1) NOT NULL DEFAULT 1.0,
  `stromhaus` int(1) DEFAULT NULL,
  `sort` int(11) NOT NULL,
  `zaehler_neu` int(5) DEFAULT 0,
  `datum_neu` date DEFAULT NULL,
  `zaehler_alt` int(5) DEFAULT 0,
  `datum_alt` date DEFAULT NULL,
  `kwh_neu` int(5) DEFAULT 0,
  `kwh_alt` int(5) DEFAULT 0,
  `preis_kWh` decimal(10,2) NOT NULL DEFAULT 0.36,
  `betrag` decimal(10,2) NOT NULL DEFAULT 0.00,
  `timestamp` timestamp NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_german2_ci;

-- --------------------------------------------------------

--
-- Tabellenstruktur für Tabelle `tbl_stromzaehler_alt`
--

CREATE TABLE `tbl_stromzaehler_alt` (
  `platznr` varchar(10) CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci NOT NULL,
  `mitgliedsnr` varchar(4) NOT NULL DEFAULT '',
  `zaehlernr` varchar(10) NOT NULL DEFAULT '',
  `faktor` decimal(10,1) NOT NULL DEFAULT 1.0,
  `stromhaus` int(1) DEFAULT NULL,
  `sort` int(11) NOT NULL,
  `zaehler_neu` int(5) DEFAULT 0,
  `datum_neu` date DEFAULT NULL,
  `zaehler_alt` int(5) DEFAULT 0,
  `datum_alt` date DEFAULT NULL,
  `kwh_neu` int(5) DEFAULT 0,
  `kwh_alt` int(5) DEFAULT 0,
  `preis_kWh` decimal(10,2) NOT NULL DEFAULT 0.36,
  `betrag` decimal(10,2) NOT NULL DEFAULT 0.00,
  `timestamp` timestamp NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_german2_ci;

-- --------------------------------------------------------

--
-- Tabellenstruktur für Tabelle `tbl_torsender`
--

CREATE TABLE `tbl_torsender` (
  `snr` int(3) NOT NULL,
  `belegung` varchar(10) NOT NULL DEFAULT 'frei',
  `mitgliedsnr` varchar(4) NOT NULL,
  `kuendigung` varchar(10) DEFAULT '',
  `timestamp` timestamp NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_german2_ci;

-- --------------------------------------------------------

--
-- Tabellenstruktur für Tabelle `tbl_umsatz`
--

CREATE TABLE `tbl_umsatz` (
  `token` varchar(10) DEFAULT NULL,
  `anzahl` int(3) NOT NULL,
  `produktnr` varchar(20) NOT NULL,
  `preis` decimal(10,2) NOT NULL,
  `info` varchar(5) DEFAULT 'nein',
  `timestamp` timestamp NOT NULL DEFAULT current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_german2_ci;

-- --------------------------------------------------------

--
-- Tabellenstruktur für Tabelle `tbl_umsatz_summen`
--

CREATE TABLE `tbl_umsatz_summen` (
  `anzahl` int(3) NOT NULL,
  `produktnr` varchar(20) NOT NULL,
  `summe` decimal(10,2) NOT NULL,
  `timestamp` timestamp NOT NULL DEFAULT current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_german2_ci;

-- --------------------------------------------------------

--
-- Tabellenstruktur für Tabelle `tbl_umsatz_summen__2019`
--

CREATE TABLE `tbl_umsatz_summen__2019` (
  `anzahl` int(3) NOT NULL,
  `produktnr` varchar(20) NOT NULL,
  `summe` decimal(10,2) NOT NULL,
  `timestamp` timestamp NOT NULL DEFAULT current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_german2_ci;

-- --------------------------------------------------------

--
-- Tabellenstruktur für Tabelle `tbl_umsatz_summen__2020`
--

CREATE TABLE `tbl_umsatz_summen__2020` (
  `anzahl` int(3) NOT NULL,
  `produktnr` varchar(20) NOT NULL,
  `summe` decimal(10,2) NOT NULL,
  `timestamp` timestamp NOT NULL DEFAULT current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_german2_ci;

-- --------------------------------------------------------

--
-- Tabellenstruktur für Tabelle `tbl_umsatz_summen__2021`
--

CREATE TABLE `tbl_umsatz_summen__2021` (
  `anzahl` int(3) NOT NULL,
  `produktnr` varchar(20) NOT NULL,
  `summe` decimal(10,2) NOT NULL,
  `timestamp` timestamp NOT NULL DEFAULT current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_german2_ci;

-- --------------------------------------------------------

--
-- Tabellenstruktur für Tabelle `tbl_umsatz__2019`
--

CREATE TABLE `tbl_umsatz__2019` (
  `token` varchar(10) DEFAULT NULL,
  `anzahl` int(3) NOT NULL,
  `produktnr` varchar(20) NOT NULL,
  `preis` decimal(10,2) NOT NULL,
  `info` varchar(5) DEFAULT 'nein',
  `timestamp` timestamp NOT NULL DEFAULT current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_german2_ci;

-- --------------------------------------------------------

--
-- Tabellenstruktur für Tabelle `tbl_umsatz__2020`
--

CREATE TABLE `tbl_umsatz__2020` (
  `token` varchar(10) DEFAULT NULL,
  `anzahl` int(3) NOT NULL,
  `produktnr` varchar(20) NOT NULL,
  `preis` decimal(10,2) NOT NULL,
  `info` varchar(5) DEFAULT 'nein',
  `timestamp` timestamp NOT NULL DEFAULT current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_german2_ci;

-- --------------------------------------------------------

--
-- Tabellenstruktur für Tabelle `tbl_umsatz__2021`
--

CREATE TABLE `tbl_umsatz__2021` (
  `token` varchar(10) DEFAULT NULL,
  `anzahl` int(3) NOT NULL,
  `produktnr` varchar(20) NOT NULL,
  `preis` decimal(10,2) NOT NULL,
  `info` varchar(5) DEFAULT 'nein',
  `timestamp` timestamp NOT NULL DEFAULT current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_german2_ci;

-- --------------------------------------------------------

--
-- Tabellenstruktur für Tabelle `tbl_warenkorb`
--

CREATE TABLE `tbl_warenkorb` (
  `id` int(11) NOT NULL,
  `token` varchar(10) NOT NULL,
  `produktnr` varchar(20) NOT NULL,
  `anzahl` int(3) NOT NULL,
  `produkt` varchar(50) NOT NULL,
  `preis` decimal(10,2) NOT NULL,
  `info` varchar(4) NOT NULL DEFAULT 'nein',
  `timestamp` timestamp NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3 COLLATE=utf8mb3_german2_ci;

--
-- Indizes der exportierten Tabellen
--

--
-- Indizes für die Tabelle `tbl_arbeitsstunden`
--
ALTER TABLE `tbl_arbeitsstunden`
  ADD UNIQUE KEY `id` (`id`);

--
-- Indizes für die Tabelle `tbl_arbeitsstunden_abrechnung`
--
ALTER TABLE `tbl_arbeitsstunden_abrechnung`
  ADD UNIQUE KEY `mgnr` (`mitgliedsnr`);

--
-- Indizes für die Tabelle `tbl_beitraege`
--
ALTER TABLE `tbl_beitraege`
  ADD UNIQUE KEY `nr` (`mitgliedsnr`);

--
-- Indizes für die Tabelle `tbl_feuerloescher`
--
ALTER TABLE `tbl_feuerloescher`
  ADD UNIQUE KEY `sort` (`sort`);

--
-- Indizes für die Tabelle `tbl_feuerloescher_alt`
--
ALTER TABLE `tbl_feuerloescher_alt`
  ADD UNIQUE KEY `sort` (`sort`);

--
-- Indizes für die Tabelle `tbl_gaeste`
--
ALTER TABLE `tbl_gaeste`
  ADD PRIMARY KEY (`id`);

--
-- Indizes für die Tabelle `tbl_gaspruefung`
--
ALTER TABLE `tbl_gaspruefung`
  ADD UNIQUE KEY `sort` (`sort`);

--
-- Indizes für die Tabelle `tbl_geburtstage`
--
ALTER TABLE `tbl_geburtstage`
  ADD UNIQUE KEY `mitgliedsnr` (`mitgliedsnr`),
  ADD UNIQUE KEY `name` (`name`,`vorname`);

--
-- Indizes für die Tabelle `tbl_guthaben`
--
ALTER TABLE `tbl_guthaben`
  ADD UNIQUE KEY `mitgliedsnr` (`token`);

--
-- Indizes für die Tabelle `tbl_guthaben_gesperrt`
--
ALTER TABLE `tbl_guthaben_gesperrt`
  ADD UNIQUE KEY `mitgliedsnr` (`token`);

--
-- Indizes für die Tabelle `tbl_guthaben__2019`
--
ALTER TABLE `tbl_guthaben__2019`
  ADD UNIQUE KEY `mitgliedsnr` (`token`);

--
-- Indizes für die Tabelle `tbl_lieferanten`
--
ALTER TABLE `tbl_lieferanten`
  ADD UNIQUE KEY `mitgliedsnr` (`lieferantnr`);

--
-- Indizes für die Tabelle `tbl_lieferanten_suche`
--
ALTER TABLE `tbl_lieferanten_suche`
  ADD PRIMARY KEY (`id`);

--
-- Indizes für die Tabelle `tbl_liegenfaecher`
--
ALTER TABLE `tbl_liegenfaecher`
  ADD UNIQUE KEY `fach` (`huette`,`lfachnr`);

--
-- Indizes für die Tabelle `tbl_mitglieder`
--
ALTER TABLE `tbl_mitglieder`
  ADD UNIQUE KEY `mitgliedsnr` (`mitgliedsnr`),
  ADD UNIQUE KEY `name` (`name`,`vorname`);

--
-- Indizes für die Tabelle `tbl_mitglieder_ehemalig`
--
ALTER TABLE `tbl_mitglieder_ehemalig`
  ADD UNIQUE KEY `mitgliedsnr` (`mitgliedsnr`),
  ADD UNIQUE KEY `name` (`name`,`vorname`);

--
-- Indizes für die Tabelle `tbl_mitglieder_iban`
--
ALTER TABLE `tbl_mitglieder_iban`
  ADD UNIQUE KEY `mitgliedsnr` (`mitgliedsnr`),
  ADD UNIQUE KEY `name` (`name`,`vorname`);

--
-- Indizes für die Tabelle `tbl_pacht`
--
ALTER TABLE `tbl_pacht`
  ADD UNIQUE KEY `mitgliedsnr` (`mitgliedsnr`);

--
-- Indizes für die Tabelle `tbl_produkte`
--
ALTER TABLE `tbl_produkte`
  ADD UNIQUE KEY `produktnr` (`produktnr`);

--
-- Indizes für die Tabelle `tbl_schliessfaecher`
--
ALTER TABLE `tbl_schliessfaecher`
  ADD UNIQUE KEY `sfachnr` (`sfachnr`);

--
-- Indizes für die Tabelle `tbl_stellplaetze`
--
ALTER TABLE `tbl_stellplaetze`
  ADD UNIQUE KEY `platznr` (`platznr`);

--
-- Indizes für die Tabelle `tbl_stromverbrauch`
--
ALTER TABLE `tbl_stromverbrauch`
  ADD UNIQUE KEY `stromverbrauch` (`mitgliedsnr`);

--
-- Indizes für die Tabelle `tbl_stromverbrauch_alt`
--
ALTER TABLE `tbl_stromverbrauch_alt`
  ADD UNIQUE KEY `stromverbrauch` (`mitgliedsnr`);

--
-- Indizes für die Tabelle `tbl_stromzaehler`
--
ALTER TABLE `tbl_stromzaehler`
  ADD UNIQUE KEY `sort` (`sort`);

--
-- Indizes für die Tabelle `tbl_stromzaehler_alt`
--
ALTER TABLE `tbl_stromzaehler_alt`
  ADD UNIQUE KEY `sort` (`sort`);

--
-- Indizes für die Tabelle `tbl_torsender`
--
ALTER TABLE `tbl_torsender`
  ADD UNIQUE KEY `tnr` (`snr`);

--
-- Indizes für die Tabelle `tbl_umsatz_summen`
--
ALTER TABLE `tbl_umsatz_summen`
  ADD UNIQUE KEY `produktnr` (`produktnr`);

--
-- Indizes für die Tabelle `tbl_umsatz_summen__2019`
--
ALTER TABLE `tbl_umsatz_summen__2019`
  ADD UNIQUE KEY `produktnr` (`produktnr`);

--
-- Indizes für die Tabelle `tbl_umsatz_summen__2020`
--
ALTER TABLE `tbl_umsatz_summen__2020`
  ADD UNIQUE KEY `produktnr` (`produktnr`);

--
-- Indizes für die Tabelle `tbl_umsatz_summen__2021`
--
ALTER TABLE `tbl_umsatz_summen__2021`
  ADD UNIQUE KEY `produktnr` (`produktnr`);

--
-- Indizes für die Tabelle `tbl_warenkorb`
--
ALTER TABLE `tbl_warenkorb`
  ADD PRIMARY KEY (`id`);

--
-- AUTO_INCREMENT für exportierte Tabellen
--

--
-- AUTO_INCREMENT für Tabelle `tbl_arbeitsstunden`
--
ALTER TABLE `tbl_arbeitsstunden`
  MODIFY `id` int(6) NOT NULL AUTO_INCREMENT;

--
-- AUTO_INCREMENT für Tabelle `tbl_gaeste`
--
ALTER TABLE `tbl_gaeste`
  MODIFY `id` int(11) NOT NULL AUTO_INCREMENT;

--
-- AUTO_INCREMENT für Tabelle `tbl_lieferanten`
--
ALTER TABLE `tbl_lieferanten`
  MODIFY `lieferantnr` int(4) NOT NULL AUTO_INCREMENT;

--
-- AUTO_INCREMENT für Tabelle `tbl_lieferanten_suche`
--
ALTER TABLE `tbl_lieferanten_suche`
  MODIFY `id` int(6) NOT NULL AUTO_INCREMENT;

--
-- AUTO_INCREMENT für Tabelle `tbl_schliessfaecher`
--
ALTER TABLE `tbl_schliessfaecher`
  MODIFY `sfachnr` int(3) NOT NULL AUTO_INCREMENT;

--
-- AUTO_INCREMENT für Tabelle `tbl_warenkorb`
--
ALTER TABLE `tbl_warenkorb`
  MODIFY `id` int(11) NOT NULL AUTO_INCREMENT;
COMMIT;

/*!40101 SET CHARACTER_SET_CLIENT=@OLD_CHARACTER_SET_CLIENT */;
/*!40101 SET CHARACTER_SET_RESULTS=@OLD_CHARACTER_SET_RESULTS */;
/*!40101 SET COLLATION_CONNECTION=@OLD_COLLATION_CONNECTION */;
