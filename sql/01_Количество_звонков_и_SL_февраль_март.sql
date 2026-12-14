-- ** КОЛИЧЕСТВО ЗВОНКОВ И SL (ФЕВРАЛЬ И МАРТ) ** --
-- Входящих звонков в феврале — 29 920, в марте — 44 076: на 14 156 больше (+47,3%).
-- SL (доля отвеченных за ≤ 20 сек) упал с 65,0% до 43,7% (−21,3 п.п.).
-- Основная причина роста — обращения по теме "Вход в приложение, пароль, SMS-код" (см. скрипт 02).
WITH step_1 AS
(SELECT
    to_char(call_start_ts, 'FMMonth') AS month_name,
    EXTRACT(MONTH FROM call_start_ts) AS month_number,
    count(*) FILTER(WHERE call_result = 'answered' AND wait_sec <= 20) AS "отвеченные звонки <= 20",
    count(*) FILTER(WHERE call_result IN('abandoned', 'answered')) AS "общее количество звонков",
    round(count(*) FILTER(WHERE call_result = 'answered' AND wait_sec <= 20) * 100.0 /
    count(*) FILTER(WHERE call_result IN('abandoned', 'answered')) , 1) AS "доля отвеченных звонков <= 20"
FROM calls
WHERE call_start_ts::date >= '2026-02-01' AND call_start_ts::date < '2026-04-01'
AND direction = 'inbound'
GROUP BY month_name, month_number)

SELECT
    month_name,
    month_number,
    "отвеченные звонки <= 20",
    "доля отвеченных звонков <= 20",
    "общее количество звонков",
    LEAD("общее количество звонков") OVER (ORDER BY month_number) AS total_calls_next_month,
    round(((LEAD("общее количество звонков") OVER (ORDER BY month_number)) - "общее количество звонков") * 100.0 / "общее количество звонков" , 1)
    AS dynamic_to_next_month
    FROM step_1;
