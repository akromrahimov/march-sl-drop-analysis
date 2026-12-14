-- ** OCCUPANCY ОПЕРАТОРОВ (ФЕВРАЛЬ И МАРТ) ** --
-- Проверка версии руководителя: стали ли операторы хуже работать в марте?
-- Occupancy операторов входящей линии: февраль — 50%, март — 57% (+7 п.п.).
-- Операторы были загружены сильнее, чем в феврале, поэтому версия не подтверждается.
SELECT
    to_char(oi.interval_start, 'FMMonth') AS MONTH,
    round(sum(oi.talk_sec + oi.hold_sec + oi.acw_sec)::NUMERIC / sum(oi.ready_sec + oi.talk_sec + oi.hold_sec + oi.acw_sec) * 100.0, 0) AS Occupancy
FROM operators o
JOIN operator_intervals oi
    ON o.operator_id = oi.operator_id
WHERE oi.interval_start::date >= '2026-02-01' AND oi.interval_start::date  < '2026-04-01'
    AND o.team = 'Входящая линия'
GROUP BY MONTH
ORDER BY MONTH;
