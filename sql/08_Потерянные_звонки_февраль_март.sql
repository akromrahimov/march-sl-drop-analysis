-- ** ПОТЕРЯННЫЕ ЗВОНКИ (ФЕВРАЛЬ И МАРТ) ** --
-- Потерянные (abandoned) входящие звонки: февраль — 2 859, март — 8 126.
-- В марте потеряно на 5 267 звонков больше (+184,2%).
SELECT
    MONTH,
    month_number,
    abandoned_calls,
    lag(abandoned_calls) OVER(ORDER BY month_number) AS prev_month,
    abandoned_calls - lag(abandoned_calls) OVER(ORDER BY month_number) AS MORE,
    round((abandoned_calls - lag(abandoned_calls) OVER(ORDER BY month_number))::NUMERIC / lag(abandoned_calls) OVER(ORDER BY month_number) * 100.0 , 1) AS pct
FROM
(SELECT
    to_char(call_start_ts, 'FMMonth') AS MONTH,
    EXTRACT(MONTH FROM call_start_ts) AS month_number,
    count(call_id) FILTER(WHERE call_result = 'abandoned') AS abandoned_calls
FROM calls
WHERE call_start_ts::date >= '2026-02-01' AND call_start_ts::date  < '2026-04-01'
    AND direction = 'inbound'
GROUP BY MONTH, month_number) t;
