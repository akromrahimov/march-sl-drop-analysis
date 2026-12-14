-- ** ТЕМАТИКА "ВХОД В ПРИЛОЖЕНИЕ" ПО ДНЯМ (МАРТ) ** --
-- Количество звонков по теме "Вход в приложение, пароль, SMS-код" за каждый день марта и доля отвеченных за ≤ 20 сек.
-- Цель: найти день, когда начался рост, и связать его с событием.
-- До 9 марта — от 27 до 100 звонков в день, 10 марта — 765. Пик — 23 марта (1 089).
-- После 24 марта звонки идут на спад, но к концу месяца держатся около 140 в день, вдвое выше нормы.
SELECT
    EXTRACT(day FROM c.call_start_ts) AS day,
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
GROUP BY day, ct.topic_name
ORDER BY day;
