-- ** ТЕМАТИКА "ВХОД В ПРИЛОЖЕНИЕ" ПО ЧАСАМ ДНЯ (МАРТ) ** --
-- Звонки по теме "Вход в приложение, пароль, SMS-код" по часам дня. Рост начинается с 8 утра, пик — в 11:00 (1 151 звонок за месяц).
-- SL ниже 20% в 11, 12, 17, 19 и 20 часов, а в 12 и 19 часов — всего около 7%.
SELECT
    EXTRACT(HOUR FROM c.call_start_ts) AS day_number,
    ct.topic_name,
    count(*) FILTER(WHERE call_result = 'answered' AND wait_sec <= 20) AS "отвеченные звонки <= 20",
    count(*) FILTER(WHERE call_result IN('abandoned', 'answered')) AS "общее количество звонков",
    round(count(*) FILTER(WHERE call_result = 'answered' AND wait_sec <= 20) * 100.0 /
    count(*) FILTER(WHERE call_result IN('abandoned', 'answered')) , 2) AS "доля отвеченных звонков <= 20"
FROM call_topics ct
JOIN calls c
ON ct.topic_id = c.topic_id
WHERE call_start_ts::date >= '2026-03-01' AND call_start_ts::date < '2026-04-01'
AND ct.topic_name = 'Вход в приложение, пароль, SMS-код'
AND direction = 'inbound'
GROUP BY day_number, ct.topic_name
ORDER BY day_number;
