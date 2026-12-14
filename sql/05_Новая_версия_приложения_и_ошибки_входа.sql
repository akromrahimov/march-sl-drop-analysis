-- ** НОВАЯ ВЕРСИЯ ПРИЛОЖЕНИЯ И ОШИБКИ ВХОДА ** --
-- 10.03.2026 вышла версия Android 5.2.0 ("Новый экран входа и биометрия").
-- В тот же день у пользователей Android резко выросли ошибки входа в приложение (login_errors):
-- в среднем 1,87 ошибки на клиента в день против 0,02 на других версиях, примерно в 90 раз больше.
-- Клиенты, которые не смогли войти, начали звонить в КЦ: 9 марта — 100 звонков по теме, 10 марта — 765.
-- На iOS та же версия вышла 17.03 и ошибок не дала, значит, проблема в Android-сборке.
-- 24.03 вышло исправление Android 5.2.1: ошибки входа и звонки по теме пошли на спад.
SELECT *
FROM app_releases
WHERE release_date >= '2026-03-01' AND release_date < '2026-04-01';

SELECT
    platform,
    app_version,
    COUNT(*) AS client_days,
    ROUND(AVG(login_errors), 2) AS avg_login_errors
FROM app_activity_daily
WHERE activity_date >= '2026-03-01' AND activity_date < '2026-04-01'
GROUP BY platform, app_version
ORDER BY platform, app_version;


SELECT
    activity_date,
    ROUND(AVG(login_errors) FILTER (WHERE platform = 'android'), 2) AS android_avg_errors,
    ROUND(AVG(login_errors) FILTER (WHERE platform = 'ios'), 2)     AS ios_avg_errors
FROM app_activity_daily
WHERE activity_date >= '2026-03-01' AND activity_date < '2026-04-01'
GROUP BY activity_date
ORDER BY activity_date;
