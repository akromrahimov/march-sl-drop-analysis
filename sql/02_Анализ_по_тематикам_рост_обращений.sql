-- ** АНАЛИЗ ПО ТЕМАТИКАМ (ФЕВРАЛЬ И МАРТ) ** --
-- Прирост дала тема "Вход в приложение, пароль, SMS-код": 1 980 обращений в феврале → 13 408 в марте,
-- на 11 428 больше (+577%). Это 81% всего прироста звонков (11 428 из 14 156).
-- SL упал по всем тематикам: очередь общая, и волна звонков по одной теме перегрузила линию.
SELECT
    to_char(c.call_start_ts, 'FMMonth') AS month_name,
    ct.topic_id,
    ct.topic_name,
    count(*) FILTER(WHERE call_result = 'answered' AND wait_sec <= 20) AS "отвеченные звонки <= 20",
    count(*) FILTER(WHERE call_result IN('abandoned', 'answered')) AS "общее количество звонков",
    round(count(*) FILTER(WHERE call_result = 'answered' AND wait_sec <= 20) * 100.0 /
    count(*) FILTER(WHERE call_result IN('abandoned', 'answered')) , 2) AS "доля отвеченных звонков <= 20"
FROM call_topics ct
JOIN calls c
    ON ct.topic_id = c.topic_id
WHERE call_start_ts::date >= '2026-02-01' AND call_start_ts::date < '2026-04-01'
    AND direction = 'inbound'
GROUP BY month_name, ct.topic_id, ct.topic_name
ORDER BY month_name;
