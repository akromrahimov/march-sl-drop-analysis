-- ** AHT ОПЕРАТОРОВ (ФЕВРАЛЬ И МАРТ) ** --
-- Средний AHT по входящим отвеченным звонкам: февраль — 5,2 мин, март — 4,9 мин (−0,3 мин, −6,6% по неокруглённым значениям).
-- Операторы обрабатывали звонки даже быстрее, поэтому версия руководителя не подтверждается.
SELECT
    to_char(call_start_ts, 'FMMonth') AS month,
    round(avg(talk_sec + hold_sec + acw_sec) / 60, 1) AS avg_aht_min
FROM calls
WHERE call_start_ts::date >= '2026-02-01' AND call_start_ts::date < '2026-04-01'
    AND direction = 'inbound'
    AND call_result = 'answered'
GROUP BY month;
