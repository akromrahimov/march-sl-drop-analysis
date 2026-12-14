-- BANK ANALYTICS LAB: полная сборка учебной БД банка (PostgreSQL 14+)
-- Запуск: psql -d bankdb -f bank_analytics_lab.sql  или в DBeaver: Execute SQL Script (Alt+X). Время: 5-15 минут.

-- =====================================================================
--  BANK ANALYTICS LAB — учебная БД розничного банка (PostgreSQL 14+)
--  Часть 1. Схема: 25 таблиц, первичные и внешние ключи, индексы
-- =====================================================================

DROP TABLE IF EXISTS experiment_assignments, experiments, complaints, surveys,
    campaign_leads, campaigns, operator_intervals, operator_shifts, calls,
    call_topics, operators, app_activity_daily, app_releases, loan_payments,
    loans, loan_applications, transactions, accounts, clients, product_tariffs,
    products, marketing_spend, acquisition_channels, branches, calendar CASCADE;

-- ---------- Справочники ----------
CREATE TABLE calendar (
    dt            date PRIMARY KEY,
    year          smallint NOT NULL,
    quarter       smallint NOT NULL,
    month         smallint NOT NULL,
    month_start   date     NOT NULL,
    week_start    date     NOT NULL,
    day_of_week   smallint NOT NULL,          -- 1 = понедельник ... 7 = воскресенье
    day_name      text     NOT NULL,
    is_weekend    boolean  NOT NULL,
    is_holiday    boolean  NOT NULL,
    holiday_name  text
);

CREATE TABLE branches (
    branch_id     smallint PRIMARY KEY,
    branch_name   text NOT NULL,
    region        text NOT NULL,
    city          text NOT NULL,
    branch_type   text NOT NULL,              -- Головной офис / Филиал / Мини-офис
    opened_date   date NOT NULL
);

CREATE TABLE acquisition_channels (
    channel_id    smallint PRIMARY KEY,
    channel_name  text NOT NULL,
    channel_type  text NOT NULL               -- offline / online / referral / partner / promo / outbound
);

CREATE TABLE marketing_spend (
    month_start   date     NOT NULL,
    channel_id    smallint NOT NULL REFERENCES acquisition_channels,
    spend_uzs     numeric(16,2) NOT NULL,
    PRIMARY KEY (month_start, channel_id)
);

CREATE TABLE products (
    product_id    smallint PRIMARY KEY,
    product_code  text UNIQUE NOT NULL,
    product_name  text NOT NULL,
    product_type  text NOT NULL,              -- debit_card / credit_card / microloan / consumer_loan / deposit / insurance
    launched_date date NOT NULL,
    is_active     boolean NOT NULL DEFAULT true
);

-- История тарифов (SCD тип 2: valid_from / valid_to)
CREATE TABLE product_tariffs (
    tariff_id       serial PRIMARY KEY,
    product_id      smallint NOT NULL REFERENCES products,
    valid_from      date NOT NULL,
    valid_to        date,                     -- NULL = действует сейчас
    monthly_fee_uzs numeric(12,2) NOT NULL DEFAULT 0,
    interest_rate   numeric(5,2),             -- % годовых
    condition_note  text
);

-- ---------- Клиенты и продукты ----------
CREATE TABLE clients (
    client_id          integer PRIMARY KEY,
    gender             char(1),
    birth_date         date,
    region             text,                  -- внимание: встречаются разные написания одного региона
    branch_id          smallint REFERENCES branches,
    registration_date  date NOT NULL,
    channel_id         smallint NOT NULL REFERENCES acquisition_channels,
    income_segment     text NOT NULL,         -- mass / middle / premium
    employment_type    text,
    is_salary_client   boolean NOT NULL,
    status             text NOT NULL,         -- active / closed (официальное закрытие)
    closed_date        date,
    is_test            boolean NOT NULL DEFAULT false
);

CREATE TABLE accounts (
    account_id     integer PRIMARY KEY,
    client_id      integer NOT NULL REFERENCES clients,
    product_id     smallint NOT NULL REFERENCES products,
    currency       char(3) NOT NULL DEFAULT 'UZS',
    open_date      date NOT NULL,
    close_date     date,
    status         text NOT NULL,             -- active / closed
    credit_limit   numeric(14,2),             -- для кредитных карт
    opening_amount numeric(16,2)              -- для депозитов
);

CREATE TABLE transactions (
    txn_id        bigint PRIMARY KEY,
    account_id    integer NOT NULL,
    txn_ts        timestamp NOT NULL,
    txn_type      text NOT NULL,              -- purchase / p2p_out / p2p_in / cash_withdrawal / topup / salary / fee / cashback
    amount_uzs    numeric(14,2) NOT NULL,
    mcc_category  text,                       -- категория покупки (только для purchase)
    txn_channel   text NOT NULL,              -- pos / ecom / atm / app
    status        text NOT NULL               -- completed / declined / reversed
);

-- ---------- Кредиты ----------
CREATE TABLE loan_applications (
    application_id   integer PRIMARY KEY,
    client_id        integer NOT NULL REFERENCES clients,
    product_id       smallint NOT NULL REFERENCES products,
    app_channel      text NOT NULL,           -- app / branch / telesales
    application_ts   timestamp NOT NULL,
    requested_amount numeric(14,2) NOT NULL,
    credit_score     smallint,
    decision         text NOT NULL,           -- approved / rejected
    decision_ts      timestamp,
    approved_amount  numeric(14,2),
    reject_reason    text
);

CREATE TABLE loans (
    loan_id          integer PRIMARY KEY,
    application_id   integer UNIQUE REFERENCES loan_applications,
    client_id        integer NOT NULL REFERENCES clients,
    account_id       integer NOT NULL REFERENCES accounts,
    product_id       smallint NOT NULL REFERENCES products,
    issue_date       date NOT NULL,
    principal_uzs    numeric(14,2) NOT NULL,
    term_months      smallint NOT NULL,
    interest_rate    numeric(5,2) NOT NULL,
    monthly_payment  numeric(14,2) NOT NULL,
    status           text NOT NULL,           -- active / closed / overdue / written_off
    closed_date      date
);

CREATE TABLE loan_payments (
    payment_id      bigint PRIMARY KEY,
    loan_id         integer NOT NULL,
    installment_no  smallint NOT NULL,
    due_date        date NOT NULL,
    due_amount      numeric(14,2) NOT NULL,
    paid_date       date,                     -- NULL = не оплачен
    paid_amount     numeric(14,2),
    dpd             smallint NOT NULL DEFAULT 0   -- days past due, дней просрочки
);

-- ---------- Мобильное приложение ----------
CREATE TABLE app_releases (
    app_version   text NOT NULL,
    platform      text NOT NULL,              -- android / ios
    release_date  date NOT NULL,
    release_notes text,
    PRIMARY KEY (app_version, platform)
);

CREATE TABLE app_activity_daily (           -- одна строка = клиент заходил в приложение в этот день
    client_id        integer NOT NULL,
    activity_date    date NOT NULL,
    platform         text NOT NULL,
    app_version      text,
    sessions_count   smallint NOT NULL,
    session_time_sec integer NOT NULL,
    login_errors     smallint NOT NULL DEFAULT 0,
    PRIMARY KEY (client_id, activity_date)
);

-- ---------- Контакт-центр ----------
CREATE TABLE operators (
    operator_id      smallint PRIMARY KEY,
    operator_code    text UNIQUE NOT NULL,
    full_name        text NOT NULL,
    team             text NOT NULL,           -- Входящая линия / Телесейлс
    role             text NOT NULL,           -- operator / supervisor
    supervisor_id    smallint REFERENCES operators,
    shift_template   text,                    -- Утро / День / Вечер / Ночь / Продажи
    hire_date        date NOT NULL,
    termination_date date
);

CREATE TABLE call_topics (
    topic_id     smallint PRIMARY KEY,
    topic_name   text NOT NULL,
    topic_group  text NOT NULL
);

CREATE TABLE operator_shifts (
    shift_id         integer PRIMARY KEY,
    operator_id      smallint NOT NULL REFERENCES operators,
    shift_date       date NOT NULL,
    scheduled_start  timestamp NOT NULL,
    scheduled_end    timestamp NOT NULL,
    actual_login     timestamp,               -- NULL = не вышел на смену
    actual_logout    timestamp,
    absence_reason   text
);

CREATE TABLE calls (
    call_id         bigint PRIMARY KEY,
    direction       text NOT NULL,            -- inbound / outbound
    client_id       integer,                  -- NULL = звонящий не идентифицирован
    operator_id     smallint,
    topic_id        smallint,
    campaign_id     smallint,                 -- для исходящих
    call_start_ts   timestamp NOT NULL,       -- входящий: попадание в очередь после IVR; исходящий: начало набора
    answer_ts       timestamp,
    end_ts          timestamp NOT NULL,
    wait_sec        integer NOT NULL DEFAULT 0,
    talk_sec        integer NOT NULL DEFAULT 0,
    hold_sec        integer NOT NULL DEFAULT 0,
    acw_sec         integer NOT NULL DEFAULT 0,
    call_result     text NOT NULL,            -- inbound: answered / abandoned / short_abandon / ivr_resolved; outbound: no_answer / busy / wrong_person / rpc
    is_transferred  boolean NOT NULL DEFAULT false
);

CREATE TABLE operator_intervals (           -- 30-минутные интервалы работы оператора (выгрузка WFM)
    operator_id       smallint NOT NULL,
    interval_start    timestamp NOT NULL,
    logged_in_sec     integer NOT NULL,      -- в системе
    ready_sec         integer NOT NULL,      -- готов, ждёт звонок
    talk_sec          integer NOT NULL,
    hold_sec          integer NOT NULL,
    acw_sec           integer NOT NULL,
    aux_break_sec     integer NOT NULL,      -- перерывы и обед
    aux_training_sec  integer NOT NULL,      -- обучение, собрания
    PRIMARY KEY (operator_id, interval_start)
);

-- ---------- Телесейлс ----------
CREATE TABLE campaigns (
    campaign_id     smallint PRIMARY KEY,
    campaign_name   text NOT NULL,
    product_id      smallint NOT NULL REFERENCES products,
    target_segment  text NOT NULL,
    start_date      date NOT NULL,
    end_date        date
);

CREATE TABLE campaign_leads (
    lead_id          integer PRIMARY KEY,
    campaign_id      smallint NOT NULL REFERENCES campaigns,
    client_id        integer NOT NULL REFERENCES clients,
    loaded_date      date NOT NULL,
    attempts         smallint NOT NULL DEFAULT 0,
    last_attempt_ts  timestamp,
    lead_status      text NOT NULL,           -- not_called / no_contact / wrong_person / refused / callback / agreed
    application_id   integer REFERENCES loan_applications,
    new_account_id   integer REFERENCES accounts
);

-- ---------- Голос клиента ----------
CREATE TABLE surveys (
    survey_id      integer PRIMARY KEY,
    survey_type    text NOT NULL,             -- CSAT (1-5, после звонка) / NPS (0-10, раз в квартал)
    client_id      integer NOT NULL,
    call_id        bigint,
    sent_ts        timestamp NOT NULL,
    responded_ts   timestamp,                 -- NULL = клиент не ответил
    score          smallint
);

CREATE TABLE complaints (
    complaint_id      integer PRIMARY KEY,
    client_id         integer REFERENCES clients,
    call_id           bigint REFERENCES calls,
    created_ts        timestamp NOT NULL,
    category          text NOT NULL,
    status            text NOT NULL,          -- resolved / in_progress
    resolved_ts       timestamp,
    compensation_uzs  numeric(12,2) NOT NULL DEFAULT 0
);

-- ---------- A/B-тесты ----------
CREATE TABLE experiments (
    experiment_id   smallint PRIMARY KEY,
    experiment_code text UNIQUE NOT NULL,
    name            text NOT NULL,
    hypothesis      text NOT NULL,
    target_group    text NOT NULL,
    primary_metric  text NOT NULL,
    start_date      date NOT NULL,
    end_date        date NOT NULL
);

CREATE TABLE experiment_assignments (
    experiment_id  smallint NOT NULL REFERENCES experiments,
    client_id      integer NOT NULL REFERENCES clients,
    variant        text NOT NULL,             -- control / treatment
    assigned_ts    timestamp NOT NULL,
    PRIMARY KEY (experiment_id, client_id)
);
-- =====================================================================
--  Часть 2. Генератор: вспомогательные функции, справочники, клиенты,
--  симуляция оттока, счета. Служебная схема gen удаляется в конце.
-- =====================================================================
DROP SCHEMA IF EXISTS gen CASCADE;
CREATE SCHEMA gen;

CREATE FUNCTION gen.rnorm() RETURNS double precision LANGUAGE sql VOLATILE AS
$$ SELECT sqrt(-2 * ln(1 - random())) * cos(2 * pi() * random()) $$;

CREATE FUNCTION gen.rpois(mu double precision) RETURNS integer LANGUAGE plpgsql VOLATILE AS $$
DECLARE l double precision; k int := 0; p double precision := 1;
BEGIN
  IF mu IS NULL OR mu <= 0 THEN RETURN 0; END IF;
  IF mu > 30 THEN RETURN greatest(0, round(mu + sqrt(mu) * gen.rnorm()))::int; END IF;
  l := exp(-mu);
  LOOP k := k + 1; p := p * random(); EXIT WHEN p <= l; END LOOP;
  RETURN k - 1;
END $$;

CREATE FUNCTION gen.pick(w double precision[]) RETURNS integer LANGUAGE plpgsql VOLATILE AS $$
DECLARE s double precision := 0; u double precision; i int;
BEGIN
  FOR i IN 1..array_length(w, 1) LOOP s := s + w[i]; END LOOP;
  u := random() * s;
  FOR i IN 1..array_length(w, 1) LOOP
    u := u - w[i];
    IF u <= 0 THEN RETURN i; END IF;
  END LOOP;
  RETURN array_length(w, 1);
END $$;

CREATE FUNCTION gen.erlang_c(a double precision, n int) RETURNS double precision LANGUAGE plpgsql IMMUTABLE AS $$
DECLARE term double precision := 1; s double precision := 1; k int; top double precision;
BEGIN
  IF n <= 0 OR a >= n THEN RETURN 1; END IF;
  IF a <= 0 THEN RETURN 0; END IF;
  FOR k IN 1..n-1 LOOP term := term * a / k; s := s + term; END LOOP;
  top := term * a / n * n / (n - a);
  RETURN top / (s + top);
END $$;

-- пересечение двух интервалов времени в секундах
CREATE FUNCTION gen.ov(a1 timestamp, a2 timestamp, b1 timestamp, b2 timestamp) RETURNS integer
LANGUAGE sql IMMUTABLE AS
$$ SELECT greatest(0, extract(epoch FROM (least(a2, b2) - greatest(a1, b1))))::int $$;

-- ---------------------------------------------------------------------
CREATE FUNCTION gen.f_reference() RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  INSERT INTO calendar
  SELECT d::date, extract(year FROM d), extract(quarter FROM d), extract(month FROM d),
         date_trunc('month', d)::date, date_trunc('week', d)::date, extract(isodow FROM d),
         (ARRAY['Понедельник','Вторник','Среда','Четверг','Пятница','Суббота','Воскресенье'])[extract(isodow FROM d)],
         extract(isodow FROM d) IN (6, 7), h.name IS NOT NULL, h.name
  FROM generate_series('2024-01-01'::date, '2026-12-31'::date, interval '1 day') d
  LEFT JOIN (VALUES
    ('2024-01-01'::date,'Новый год'),('2024-03-08','Международный женский день'),('2024-03-21','Навруз'),
    ('2024-04-10','Рамазан хайит'),('2024-05-09','День памяти и почестей'),('2024-06-16','Курбан хайит'),
    ('2024-09-01','День независимости'),('2024-10-01','День учителей'),('2024-12-08','День Конституции'),
    ('2025-01-01','Новый год'),('2025-03-08','Международный женский день'),('2025-03-21','Навруз'),
    ('2025-03-30','Рамазан хайит'),('2025-05-09','День памяти и почестей'),('2025-06-06','Курбан хайит'),
    ('2025-09-01','День независимости'),('2025-10-01','День учителей'),('2025-12-08','День Конституции'),
    ('2026-01-01','Новый год'),('2026-03-08','Международный женский день'),('2026-03-20','Рамазан хайит'),
    ('2026-03-21','Навруз'),('2026-05-09','День памяти и почестей'),('2026-05-27','Курбан хайит'),
    ('2026-09-01','День независимости'),('2026-10-01','День учителей'),('2026-12-08','День Конституции')
  ) h(dt, name) ON h.dt = d::date;

  INSERT INTO branches VALUES
   (1,'Головной офис','Ташкент','Ташкент','Головной офис','2015-03-01'),
   (2,'Филиал Юнусабад','Ташкент','Ташкент','Филиал','2016-05-12'),
   (3,'Филиал Чиланзар','Ташкент','Ташкент','Филиал','2016-09-01'),
   (4,'Филиал Мирзо-Улугбек','Ташкент','Ташкент','Филиал','2018-02-15'),
   (5,'Мини-офис Сергели','Ташкент','Ташкент','Мини-офис','2021-06-10'),
   (6,'Филиал Чирчик','Ташкентская область','Чирчик','Филиал','2019-04-01'),
   (7,'Филиал Самарканд','Самаркандская область','Самарканд','Филиал','2017-03-20'),
   (8,'Филиал Бухара','Бухарская область','Бухара','Филиал','2018-07-02'),
   (9,'Филиал Фергана','Ферганская область','Фергана','Филиал','2018-10-15'),
   (10,'Филиал Андижан','Андижанская область','Андижан','Филиал','2019-02-01'),
   (11,'Филиал Наманган','Наманганская область','Наманган','Филиал','2019-08-19'),
   (12,'Филиал Карши','Кашкадарьинская область','Карши','Филиал','2020-03-02'),
   (13,'Мини-офис Навои','Навоийская область','Навои','Мини-офис','2022-05-16'),
   (14,'Мини-офис Ургенч','Хорезмская область','Ургенч','Мини-офис','2022-09-01'),
   (15,'Мини-офис Термез','Сурхандарьинская область','Термез','Мини-офис','2023-04-03');

  INSERT INTO acquisition_channels VALUES
   (1,'Отделение банка','offline'),
   (2,'Мобильное приложение (органика)','online'),
   (3,'Таргетированная реклама','online'),
   (4,'Реферальная программа «Приведи друга»','referral'),
   (5,'Партнёры (маркетплейсы, магазины)','partner'),
   (6,'Акция «Кешбэк 20% на 3 месяца»','promo'),
   (7,'Телемаркетинг','outbound');

  INSERT INTO products VALUES
   (1,'DC_CLASSIC','Дебетовая карта Classic','debit_card','2015-03-01',true),
   (2,'DC_GOLD','Дебетовая карта Gold','debit_card','2017-01-10',true),
   (3,'CC_STANDARD','Кредитная карта с льготным периодом','credit_card','2019-05-20',true),
   (4,'ML_ONLINE','Онлайн-микрозайм','microloan','2021-02-01',true),
   (5,'CL_CONSUMER','Потребительский кредит','consumer_loan','2016-01-15',true),
   (6,'DEP_SAVINGS','Накопительный счёт','deposit','2020-06-01',true),
   (7,'DEP_TERM12','Срочный депозит 12 месяцев','deposit','2016-01-15',true),
   (8,'INS_CARD','Страхование карты от мошенничества','insurance','2023-11-01',true);

  INSERT INTO product_tariffs (product_id, valid_from, valid_to, monthly_fee_uzs, interest_rate, condition_note) VALUES
   (1,'2015-03-01','2026-03-31',0,NULL,'Обслуживание бесплатно'),
   (1,'2026-04-01','2026-07-31',10000,NULL,'Плата за обслуживание 10 000 сум в месяц'),
   (1,'2026-08-01',NULL,10000,NULL,'10 000 сум в месяц, бесплатно при тратах от 1 000 000 сум в месяц или для зарплатных клиентов'),
   (2,'2017-01-10',NULL,25000,NULL,'Плата за обслуживание 25 000 сум в месяц'),
   (3,'2019-05-20','2025-12-31',0,34.00,'Льготный период 55 дней'),
   (3,'2026-01-01',NULL,0,36.00,'Льготный период 55 дней'),
   (4,'2021-02-01',NULL,0,48.00,'Срок 3–12 месяцев, сумма 1–12 млн сум'),
   (5,'2016-01-15',NULL,0,28.00,'Срок 12–36 месяцев, сумма 10–80 млн сум'),
   (6,'2020-06-01','2026-01-31',0,18.00,'Пополнение и снятие без ограничений'),
   (6,'2026-02-01',NULL,0,16.00,'Пополнение и снятие без ограничений'),
   (7,'2016-01-15','2026-01-31',0,22.00,'Без досрочного снятия'),
   (7,'2026-02-01',NULL,0,20.00,'Без досрочного снятия'),
   (8,'2023-11-01',NULL,7000,NULL,'Ежемесячная страховая премия');

  INSERT INTO call_topics VALUES
   (1,'Блокировка и разблокировка карты','Карты'),
   (2,'Вход в приложение, пароль, SMS-код','Приложение'),
   (3,'Переводы и платежи','Операции'),
   (4,'Комиссии и тарифы','Тарифы'),
   (5,'Кредит: условия и оформление','Кредиты'),
   (6,'Погашение и задолженность','Кредиты'),
   (7,'Депозиты и накопления','Депозиты'),
   (8,'Баланс и выписка','Информация'),
   (9,'Кешбэк и бонусы','Акции'),
   (10,'Жалоба на обслуживание','Жалобы'),
   (11,'Мошенничество, спорная операция','Безопасность'),
   (12,'Прочие вопросы','Прочее');

  INSERT INTO app_releases VALUES
   ('4.8.0','android','2025-11-20','Новый раздел «Кешбэк»'),('4.8.0','ios','2025-11-21','Новый раздел «Кешбэк»'),
   ('4.9.0','android','2026-01-15','Переводы по номеру телефона'),('4.9.0','ios','2026-01-16','Переводы по номеру телефона'),
   ('5.0.0','android','2026-02-12','Новый дизайн главного экрана'),('5.0.0','ios','2026-02-13','Новый дизайн главного экрана'),
   ('5.2.0','android','2026-03-10','Новый экран входа и биометрия'),('5.2.0','ios','2026-03-17','Новый экран входа и биометрия'),
   ('5.2.1','android','2026-03-24','Исправления ошибок'),
   ('5.3.0','android','2026-05-05','Онлайн-заявка на кредит'),('5.3.0','ios','2026-05-05','Онлайн-заявка на кредит'),
   ('5.4.0','android','2026-06-23','Улучшения производительности'),('5.4.0','ios','2026-06-24','Улучшения производительности'),
   ('5.5.0','android','2026-08-11','Раздел «Мои цели»'),('5.5.0','ios','2026-08-12','Раздел «Мои цели»'),
   ('5.6.0','android','2026-10-01','Оплата по QR-коду'),('5.6.0','ios','2026-10-02','Оплата по QR-коду'),
   ('5.7.0','android','2026-11-12','Исправления ошибок'),('5.7.0','ios','2026-11-12','Исправления ошибок');

  INSERT INTO experiments VALUES
   (1,'ONB-2026-05','Новый онбординг в приложении',
    'Пошаговый онбординг с подсказками повысит долю клиентов, совершивших первую операцию в первые 14 дней',
    'Новые клиенты, пришедшие через приложение и рекламу','Активация: первая операция за 14 дней','2026-05-01','2026-06-30'),
   (2,'RET-2026-08','Персональный кешбэк 5% для группы риска оттока',
    'Персональный кешбэк на 3 месяца снизит отток клиентов из группы риска',
    'Клиенты из группы риска оттока (модель банка), стаж от 3 месяцев','Отток через 90 дней','2026-08-01','2026-10-31');
END $$;

-- ---------------------------------------------------------------------
CREATE FUNCTION gen.f_clients(p_n integer) RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  CREATE TABLE gen.reg_month AS
  WITH m AS (
    SELECT d::date AS m, row_number() OVER (ORDER BY d) - 1 AS k
    FROM generate_series('2024-07-01'::date, '2026-11-01'::date, interval '1 month') d
  ), w AS (
    SELECT m, power(1.03, k) AS w_base,
           CASE m WHEN '2025-08-01' THEN 1.1 WHEN '2025-09-01' THEN 1.5 WHEN '2025-10-01' THEN 0.9 ELSE 0 END AS w_promo
    FROM m
  )
  SELECT m, round(p_n * (w_base + w_promo) / sum(w_base + w_promo) OVER ())::int AS n,
         w_promo / (w_base + w_promo) AS promo_share
  FROM w;

  CREATE TABLE gen.cl AS
  WITH s AS (
    SELECT rm.m, rm.promo_share FROM gen.reg_month rm CROSS JOIN LATERAL generate_series(1, rm.n)
  ), r0 AS (
    SELECT m, promo_share, random() AS u_ord,
           random() u_day, random() u_ch, random() u_ch2, random() u_seg, random() u_sal, random() u_reg,
           random() u_reg2, random() u_g, random() u_emp, random() u_svc, random() u_plat, random() u_gold,
           random() u_cc, random() u_cc2, random() u_dep, random() u_dep2, random() u_act, random() u_act2,
           gen.rnorm() z_age, gen.rnorm() z_act, gen.rnorm() z_sp, gen.rnorm() z_sc
    FROM s
  ), r AS (
    SELECT row_number() OVER (ORDER BY m, u_ord)::int AS client_id, r0.* FROM r0
  ), a AS (
    SELECT r.*,
      (m + floor(u_day * extract(day FROM (m + interval '1 month' - interval '1 day')))::int) AS reg_date,
      CASE WHEN u_ch < promo_share THEN 6
           ELSE (ARRAY[1,2,3,4,5,7])[gen.pick(ARRAY[30, 22 + 8 * least(1, (m - '2024-07-01'::date) / 870.0), 20, 10, 10, 5])]
      END AS channel_id,
      least(75, 18 + round(exp(2.65 + 0.5 * z_age)))::int AS age
    FROM r
  ), b AS (
    SELECT a.*,
      CASE WHEN channel_id = 6 THEN CASE WHEN u_seg < 0.86 THEN 'mass' WHEN u_seg < 0.98 THEN 'middle' ELSE 'premium' END
           ELSE CASE WHEN u_seg < 0.69 THEN 'mass' WHEN u_seg < 0.93 THEN 'middle' ELSE 'premium' END END AS seg,
      gen.pick(ARRAY[40,8,10,6,8,7,7,5,3,3,3]) AS reg_idx
    FROM a
  )
  SELECT client_id, reg_date, channel_id, seg, age,
    u_sal < CASE channel_id WHEN 1 THEN 0.36 WHEN 6 THEN 0.07 WHEN 7 THEN 0.18 ELSE 0.20 END
            * CASE seg WHEN 'premium' THEN 1.6 WHEN 'middle' THEN 1.25 ELSE 1 END AS salary,
    (ARRAY['Ташкент','Ташкентская область','Самаркандская область','Бухарская область','Ферганская область',
           'Андижанская область','Наманганская область','Кашкадарьинская область','Навоийская область',
           'Хорезмская область','Сурхандарьинская область'])[reg_idx] AS region,
    CASE reg_idx WHEN 1 THEN 1 + floor(u_reg2 * 5)::int ELSE reg_idx + 4 END AS branch_id,
    CASE WHEN u_g < 0.52 THEN 'M' ELSE 'F' END AS gender,
    CASE WHEN age < 22 AND u_emp < 0.55 THEN 'Студент'
         WHEN age >= 60 AND u_emp < 0.65 THEN 'Пенсионер'
         WHEN u_emp < 0.62 THEN 'Наёмный работник'
         WHEN u_emp < 0.80 THEN 'Индивидуальный предприниматель'
         ELSE 'Самозанятый' END AS employment,
    exp(0.38 * z_act) AS activity,
    exp(0.55 * z_sp) * CASE seg WHEN 'premium' THEN 6 WHEN 'middle' THEN 2.3 ELSE 1 END AS spend_level,
    u_svc < 0.12 AS svc_problem,
    least(850, greatest(300, round(635 + 75 * z_sc + CASE seg WHEN 'premium' THEN 45 WHEN 'middle' THEN 15 ELSE 0 END
                                   + CASE WHEN u_sal < 0.2 THEN 25 ELSE 0 END - CASE WHEN age < 23 THEN 30 ELSE 0 END)))::int AS score,
    CASE WHEN u_plat < 0.72 THEN 'android' WHEN u_plat < 0.97 THEN 'ios' ELSE 'web' END AS platform,
    u_gold < CASE seg WHEN 'premium' THEN 0.7 WHEN 'middle' THEN 0.15 ELSE 0.02 END AS gold,
    CASE WHEN u_cc < CASE seg WHEN 'premium' THEN 0.45 WHEN 'middle' THEN 0.25 ELSE 0.09 END
         THEN 1 + floor(u_cc2 * 8)::int END AS cc_delay_m,
    CASE WHEN u_dep < CASE seg WHEN 'premium' THEN 0.45 WHEN 'middle' THEN 0.2 ELSE 0.06 END
         THEN floor(u_dep2 * 10)::int END AS dep_delay_m,
    random() < 0.6 AS dep_term,
    u_act < CASE channel_id WHEN 1 THEN 0.04 WHEN 2 THEN 0.08 WHEN 3 THEN 0.13 WHEN 4 THEN 0.05
                            WHEN 5 THEN 0.09 WHEN 6 THEN 0.03 ELSE 0.07 END AS never_active,
    least(60, floor(-ln(1 - u_act2) * CASE WHEN channel_id IN (2, 3) THEN 6 ELSE 3 END))::int AS act_delay
  FROM b;

  ALTER TABLE gen.cl ADD PRIMARY KEY (client_id);
  ALTER TABLE gen.cl ADD COLUMN activation_date date, ADD COLUMN low_spender boolean,
    ADD COLUMN churn_month date, ADD COLUMN onb_variant text, ADD COLUMN ret_variant text,
    ADD COLUMN closed_date date, ADD COLUMN main_acc int, ADD COLUMN cc_acc int, ADD COLUMN cc_open date,
    ADD COLUMN dep_acc int, ADD COLUMN dep_open date;

  -- A/B-тест онбординга: новые клиенты из приложения и рекламы, май–июнь 2026
  UPDATE gen.cl SET onb_variant = CASE WHEN random() < 0.5 THEN 'control' ELSE 'treatment' END
  WHERE reg_date BETWEEN '2026-05-01' AND '2026-06-30' AND channel_id IN (2, 3);
  UPDATE gen.cl SET never_active = never_active AND random() < 0.55,
                    act_delay = act_delay / 2
  WHERE onb_variant = 'treatment';

  UPDATE gen.cl SET activation_date = CASE WHEN NOT never_active THEN reg_date + act_delay END;

  UPDATE gen.cl c SET low_spender = (NOT c.gold AND NOT c.salary AND c.spend_level < q.p40)
  FROM (SELECT percentile_cont(0.45) WITHIN GROUP (ORDER BY spend_level) AS p40 FROM gen.cl) q;
END $$;

-- ---------------------------------------------------------------------
-- Симуляция оттока по месяцам жизни клиента
CREATE FUNCTION gen.f_churn() RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  CREATE TABLE gen.cm AS
  SELECT x.client_id, x.m, x.t, x.u,
    least(0.6,
      CASE WHEN x.t = 0 THEN 0.02 WHEN x.t <= 2 THEN 0.055 WHEN x.t <= 5 THEN 0.032 WHEN x.t <= 11 THEN 0.02 ELSE 0.014 END
    * CASE WHEN c.salary THEN 0.35 ELSE 1 END
    * CASE WHEN c.dep_delay_m IS NOT NULL AND x.t >= c.dep_delay_m THEN 0.55 ELSE 1 END
    * CASE WHEN c.cc_delay_m IS NOT NULL AND x.t >= c.cc_delay_m THEN 0.75 ELSE 1 END
    * CASE c.seg WHEN 'premium' THEN 0.6 WHEN 'middle' THEN 0.85 ELSE 1 END
    * CASE WHEN c.channel_id = 6 AND x.t BETWEEN 1 AND 4 THEN 3.0
           WHEN c.channel_id = 6 THEN 1.3
           WHEN c.channel_id = 4 THEN 0.7
           WHEN c.channel_id = 3 THEN 1.15
           WHEN c.channel_id = 7 THEN 1.2 ELSE 1 END
    * CASE WHEN c.svc_problem THEN 2.1 ELSE 1 END
    * CASE WHEN c.age < 25 THEN 1.25 ELSE 1 END
    * CASE WHEN c.low_spender AND x.m BETWEEN '2026-04-01' AND '2026-07-01' THEN 3.0
           WHEN c.low_spender AND x.m >= '2026-08-01' THEN 1.3 ELSE 1 END
    * CASE WHEN c.platform = 'android' AND x.m = '2026-03-01' THEN 2.2
           WHEN c.platform = 'android' AND x.m = '2026-04-01' THEN 1.4 ELSE 1 END
    * CASE WHEN extract(month FROM x.m) = 1 THEN 1.15 ELSE 1 END) AS h
  FROM (
    SELECT c.client_id, m::date AS m,
           ((extract(year FROM m) - extract(year FROM c.reg_date)) * 12
             + extract(month FROM m) - extract(month FROM c.reg_date))::int AS t,
           random() AS u
    FROM gen.cl c
    CROSS JOIN LATERAL generate_series(date_trunc('month', c.reg_date), '2026-11-01'::date, interval '1 month') m
    WHERE NOT c.never_active
  ) x
  JOIN gen.cl c ON c.client_id = x.client_id;

  CREATE INDEX ON gen.cm (client_id, m);

  -- проход 1: отток без учёта эксперимента
  UPDATE gen.cl c SET churn_month = q.cm
  FROM (SELECT client_id, min(m) AS cm FROM gen.cm WHERE u < h GROUP BY client_id) q
  WHERE q.client_id = c.client_id;

  -- A/B-тест удержания: выборка из «группы риска» среди живых на 01.08.2026
  UPDATE gen.cl c SET ret_variant = CASE WHEN random() < 0.5 THEN 'control' ELSE 'treatment' END
  FROM (
    SELECT client_id FROM gen.cl
    WHERE NOT never_active AND reg_date <= '2026-04-30'
      AND (churn_month IS NULL OR churn_month >= '2026-08-01')
      AND (svc_problem OR low_spender OR channel_id = 6 OR (age < 25 AND NOT salary))
    ORDER BY random() LIMIT 6000
  ) s WHERE s.client_id = c.client_id;

  -- проход 2: эффект кешбэка в тестовой группе (август–октябрь)
  UPDATE gen.cl c SET churn_month = q.cm
  FROM (SELECT x.client_id, min(x.m) AS cm
        FROM gen.cm x JOIN gen.cl c2 USING (client_id)
        WHERE c2.ret_variant = 'treatment'
          AND x.u < x.h * CASE WHEN x.m BETWEEN '2026-08-01' AND '2026-10-01' THEN 0.6 ELSE 1 END
        GROUP BY x.client_id) q
  WHERE q.client_id = c.client_id AND c.ret_variant = 'treatment';
  UPDATE gen.cl c SET churn_month = NULL
  WHERE c.ret_variant = 'treatment'
    AND NOT EXISTS (SELECT 1 FROM gen.cm x WHERE x.client_id = c.client_id
                    AND x.u < x.h * CASE WHEN x.m BETWEEN '2026-08-01' AND '2026-10-01' THEN 0.6 ELSE 1 END);

  -- неактивированные клиенты: «ушли» в месяц регистрации
  UPDATE gen.cl SET churn_month = date_trunc('month', reg_date) WHERE never_active;

  -- официальное закрытие: только часть ушедших приходит закрыть счёт
  UPDATE gen.cl SET closed_date = cd
  FROM (SELECT client_id,
               (churn_month + interval '1 month')::date + (15 + floor(random() * 120))::int AS cd,
               random() AS u
        FROM gen.cl WHERE churn_month IS NOT NULL) q
  WHERE q.client_id = gen.cl.client_id
    AND q.u < CASE WHEN gen.cl.never_active THEN 0.2 ELSE 0.35 END
    AND q.cd <= '2026-11-30';
END $$;

-- ---------------------------------------------------------------------
CREATE FUNCTION gen.f_clients_insert() RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  INSERT INTO clients
  SELECT client_id, gender,
         CASE WHEN random() < 0.03 THEN NULL
              ELSE (reg_date - make_interval(years => age) - (floor(random() * 360))::int * interval '1 day')::date END,
         CASE WHEN region = 'Ташкент' AND random() < 0.07
              THEN (ARRAY['г. Ташкент','Toshkent','ташкент','Ташкент '])[1 + floor(random() * 4)::int]
              ELSE region END,
         branch_id, reg_date, channel_id, seg, employment, salary,
         CASE WHEN closed_date IS NULL THEN 'active' ELSE 'closed' END, closed_date, false
  FROM gen.cl;

  -- тестовые записи (ловушка для аналитика: их нужно исключать)
  INSERT INTO clients
  SELECT 900000 + g, 'M', '1990-01-01', 'TEST', 1, '2024-07-01', 1, 'mass', 'Тест', false, 'active', NULL, true
  FROM generate_series(1, 12) g;
END $$;

-- ---------------------------------------------------------------------
CREATE FUNCTION gen.f_accounts() RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  -- основная карта
  UPDATE gen.cl SET main_acc = client_id;
  INSERT INTO accounts
  SELECT client_id, client_id, CASE WHEN gold THEN 2 ELSE 1 END, 'UZS', reg_date, closed_date,
         CASE WHEN closed_date IS NULL THEN 'active' ELSE 'closed' END, NULL, NULL
  FROM gen.cl;
  INSERT INTO accounts
  SELECT 900000 + g, 900000 + g, 1, 'UZS', '2024-07-01', NULL, 'active', NULL, NULL FROM generate_series(1, 12) g;

  -- кредитная карта
  UPDATE gen.cl SET cc_open = (date_trunc('month', reg_date) + cc_delay_m * interval '1 month')::date + floor(random() * 27)::int
  WHERE cc_delay_m IS NOT NULL AND NOT never_active;
  UPDATE gen.cl SET cc_open = NULL
  WHERE cc_open IS NOT NULL AND (cc_open > '2026-11-30' OR (churn_month IS NOT NULL AND cc_open >= churn_month));
  UPDATE gen.cl SET cc_acc = 100000 + client_id WHERE cc_open IS NOT NULL;
  INSERT INTO accounts
  SELECT cc_acc, client_id, 3, 'UZS', cc_open, closed_date, CASE WHEN closed_date IS NULL THEN 'active' ELSE 'closed' END,
         round((CASE seg WHEN 'premium' THEN 40e6 WHEN 'middle' THEN 15e6 ELSE 6e6 END * (0.6 + random() * 0.8)) / 500000) * 500000,
         NULL
  FROM gen.cl WHERE cc_acc IS NOT NULL;

  -- депозит
  UPDATE gen.cl SET dep_open = (date_trunc('month', reg_date) + dep_delay_m * interval '1 month')::date + floor(random() * 27)::int
  WHERE dep_delay_m IS NOT NULL AND NOT never_active;
  UPDATE gen.cl SET dep_open = NULL
  WHERE dep_open IS NOT NULL AND (dep_open > '2026-11-30' OR (churn_month IS NOT NULL AND dep_open >= churn_month));
  UPDATE gen.cl SET dep_acc = 200000 + client_id WHERE dep_open IS NOT NULL;

  CREATE TABLE gen.dep AS
  SELECT c.dep_acc AS account_id, c.client_id, CASE WHEN c.dep_term THEN 7 ELSE 6 END AS product_id, c.dep_open AS open_date,
         round((CASE c.seg WHEN 'premium' THEN 90e6 WHEN 'middle' THEN 18e6 ELSE 4e6 END * exp(0.6 * gen.rnorm()))::numeric, -5) AS amount,
         c.churn_month, c.closed_date, random() AS u_renew
  FROM gen.cl c WHERE c.dep_acc IS NOT NULL;

  -- закрытие: при уходе клиента деньги выводятся; срочный — по окончании срока
  INSERT INTO accounts
  SELECT account_id, client_id, product_id, 'UZS', open_date,
         cl_date, CASE WHEN cl_date IS NULL THEN 'active' ELSE 'closed' END, NULL, amount
  FROM (
    SELECT d.*,
      CASE WHEN d.product_id = 7 AND (d.open_date + 365) <= '2026-11-30'
                AND (d.churn_month IS NULL OR d.open_date + 365 < d.churn_month) THEN d.open_date + 365
           WHEN d.churn_month IS NOT NULL THEN least(coalesce(d.closed_date, '2026-11-30'), d.churn_month + 20)
           ELSE d.closed_date END AS cl_date
    FROM gen.dep d) z;

  -- продление срочного депозита (55%): новый счёт в день закрытия старого
  INSERT INTO accounts
  SELECT 300000 + d.client_id, d.client_id, 7, 'UZS', d.open_date + 365,
         CASE WHEN d.churn_month IS NOT NULL THEN least(coalesce(d.closed_date, '2026-11-30'), d.churn_month + 20) END,
         CASE WHEN d.churn_month IS NOT NULL AND least(coalesce(d.closed_date, '2026-11-30'), d.churn_month + 20) <= '2026-11-30'
              THEN 'closed' ELSE 'active' END, NULL,
         round(d.amount * (1.05 + random() * 0.2)::numeric, -5)
  FROM gen.dep d
  WHERE d.product_id = 7 AND d.open_date + 365 <= '2026-11-30'
    AND (d.churn_month IS NULL OR d.open_date + 365 < d.churn_month) AND d.u_renew < 0.55;
END $$;
-- =====================================================================
--  Часть 3. Генератор: транзакции, мобильное приложение, кредиты
-- =====================================================================

-- окно активности клиентов в месяце
CREATE FUNCTION gen.f_window(p_month date) RETURNS void LANGUAGE plpgsql AS $$
DECLARE v_end date := (p_month + interval '1 month' - interval '1 day')::date;
BEGIN
  DROP TABLE IF EXISTS gen.tw;
  CREATE TABLE gen.tw AS
  SELECT c.client_id, c.main_acc, c.cc_acc, c.cc_open, c.seg, c.activity, c.spend_level, c.salary, c.gold,
         c.low_spender, c.platform, c.channel_id, c.ret_variant, c.reg_date, c.svc_problem,
         greatest(p_month, c.activation_date) AS d1,
         CASE WHEN c.churn_month = p_month THEN least(v_end, p_month + 16) ELSE v_end END AS d2,
         CASE WHEN c.churn_month = p_month THEN 0.6
              WHEN c.churn_month = (p_month + interval '1 month')::date THEN 0.5
              WHEN c.churn_month = (p_month + interval '2 month')::date THEN 0.75 ELSE 1 END AS decay,
         ((extract(year FROM p_month) - extract(year FROM c.reg_date)) * 12
          + extract(month FROM p_month) - extract(month FROM c.reg_date))::int AS t,
         extract(day FROM v_end)::int AS dim
  FROM gen.cl c
  WHERE c.activation_date IS NOT NULL AND c.activation_date <= v_end
    AND (c.churn_month IS NULL OR c.churn_month >= p_month);
  DELETE FROM gen.tw WHERE d2 < d1;
END $$;

-- ---------------------------------------------------------------------
CREATE FUNCTION gen.f_txn(p_month date) RETURNS void LANGUAGE plpgsql AS $$
DECLARE v_off bigint;
BEGIN
  PERFORM gen.f_window(p_month);
  SELECT coalesce(max(txn_id), 0) INTO v_off FROM transactions;

  INSERT INTO transactions
  SELECT v_off + row_number() OVER (ORDER BY ts, acc), acc, ts, typ, amt, mcc, ch, st
  FROM (
    -- обычные операции клиента
    SELECT CASE WHEN typ = 'purchase' AND cc_acc IS NOT NULL AND cc_open <= day AND u_acc < 0.35 THEN cc_acc ELSE main_acc END AS acc,
           day + (h - 1) * interval '1 hour' + floor(u_m * 3600) * interval '1 second' AS ts,
           typ,
           greatest(1000, round((CASE typ WHEN 'purchase' THEN 65000 * power(spend_level, 0.7) * exp(0.95 * z)
                                          WHEN 'p2p_out' THEN 220000 * power(spend_level, 0.6) * exp(0.9 * z)
                                          WHEN 'p2p_in' THEN 260000 * power(spend_level, 0.6) * exp(0.9 * z)
                                          WHEN 'cash_withdrawal' THEN 380000 * power(spend_level, 0.6) * exp(0.7 * z)
                                          ELSE 450000 * power(spend_level, 0.6) * exp(0.8 * z) END)::numeric,
                                CASE WHEN typ = 'cash_withdrawal' THEN -4 ELSE -2 END)) AS amt,
           CASE WHEN typ = 'purchase' THEN mcc END AS mcc,
           CASE WHEN typ = 'purchase' AND (mcc = 'Онлайн-покупки' OR u_s < 0.12) THEN 'ecom'
                WHEN typ = 'purchase' THEN 'pos'
                WHEN typ = 'cash_withdrawal' THEN 'atm' ELSE 'app' END AS ch,
           CASE WHEN u_st < 0.025 + CASE WHEN typ = 'purchase' AND cc_acc IS NOT NULL THEN 0.015 ELSE 0 END THEN 'declined'
                WHEN u_st > 0.992 THEN 'reversed' ELSE 'completed' END AS st
    FROM (
      SELECT x.*, g.*,
             x.d1 + floor(g.u_d * (x.d2 - x.d1 + 1))::int AS day,
             CASE WHEN g.u_t < 0.58 THEN 'purchase' WHEN g.u_t < 0.73 THEN 'p2p_out' WHEN g.u_t < 0.83 THEN 'p2p_in'
                  WHEN g.u_t < 0.90 THEN 'cash_withdrawal' ELSE 'topup' END AS typ,
             (ARRAY['Продукты','Рестораны и кафе','Транспорт и такси','АЗС','Аптеки','Онлайн-покупки',
                    'Одежда и обувь','Связь и интернет','Коммунальные платежи','Развлечения','Электроника'])[g.k] AS mcc
      FROM (
        SELECT tw.*, gen.rpois(
                 CASE seg WHEN 'premium' THEN 6.2 WHEN 'middle' THEN 4.6 ELSE 3.2 END * activity * decay
               * (d2 - d1 + 1)::double precision / dim
               * CASE extract(month FROM p_month) WHEN 12 THEN 1.2 WHEN 3 THEN 1.08 ELSE 1 END
               * CASE WHEN low_spender AND p_month >= '2026-04-01' THEN 0.85 ELSE 1 END
               * CASE WHEN platform = 'android' AND p_month = '2026-03-01' THEN 0.9 ELSE 1 END
               * CASE WHEN ret_variant = 'treatment' AND p_month BETWEEN '2026-08-01' AND '2026-10-01' THEN 1.15 ELSE 1 END
               ) AS n
        FROM gen.tw
      ) x
      CROSS JOIN LATERAL (
        SELECT random() u_t, random() u_d, random() u_m, random() u_s, random() u_acc, random() u_st,
               gen.rnorm() z,
               gen.pick(ARRAY[0.4,0.2,0.1,0.1,0.2,0.5,1.5,3.5,5.5,6.5,7,7.5,8,7.5,7,6.8,6.8,7.2,7.5,7,5.5,3.5,1.8,0.8]) h,
               gen.pick(ARRAY[30,12,10,6,6,10,6,6,5,5,4]) k
        FROM generate_series(1, x.n)
      ) g
    ) y

    UNION ALL
    -- зарплата (10-го числа) и аванс (25-го) у зарплатных клиентов
    SELECT main_acc, p_month + (dd - 1) + (9 * 3600 + floor(random() * 7200)) * interval '1 second', 'salary',
           round((CASE seg WHEN 'premium' THEN 32e6 WHEN 'middle' THEN 11e6 ELSE 4.5e6 END
                  * power(spend_level, 0.25) * (0.92 + 0.16 * random()) * CASE WHEN dd = 25 THEN 0.4 ELSE 1 END)::numeric, -3),
           NULL, 'bank', 'completed'
    FROM gen.tw CROSS JOIN (VALUES (10), (25)) v(dd)
    WHERE salary AND p_month + (dd - 1) BETWEEN d1 AND d2 AND (dd = 10 OR client_id % 5 < 2)

    UNION ALL
    -- плата за обслуживание Classic (с 01.04.2026) и Gold
    SELECT main_acc, p_month + time '00:05' + floor(random() * 3000) * interval '1 second', 'fee',
           CASE WHEN gold THEN 25000 ELSE 10000 END, NULL, 'bank', 'completed'
    FROM gen.tw
    WHERE d1 = p_month AND (gold OR (NOT salary AND p_month >= '2026-04-01' AND (p_month <= '2026-07-01' OR low_spender)))

    UNION ALL
    -- кешбэк: акция для новых клиентов и тестовая группа эксперимента удержания
    SELECT main_acc, p_month + 27 + time '03:00' + floor(random() * 3600) * interval '1 second', 'cashback',
           round((CASE WHEN channel_id = 6 AND t BETWEEN 1 AND 3 THEN 50000 + random() * 200000
                       ELSE 20000 + random() * 130000 END)::numeric, -2),
           NULL, 'bank', 'completed'
    FROM gen.tw
    WHERE d2 >= p_month + 27
      AND ((channel_id = 6 AND t BETWEEN 1 AND 3)
           OR (ret_variant = 'treatment' AND p_month BETWEEN '2026-08-01' AND '2026-10-01'))
  ) q;
END $$;

-- ---------------------------------------------------------------------
CREATE FUNCTION gen.f_app(p_month date) RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  PERFORM gen.f_window(p_month);
  INSERT INTO app_activity_daily
  SELECT DISTINCT ON (client_id, dt) client_id, dt, platform, ver,
         CASE WHEN ver = '5.2.0' AND platform = 'android' THEN 1 + gen.rpois(2.2) ELSE gen.rpois(1.3) + 1 END,
         CASE WHEN ver = '5.2.0' AND platform = 'android' THEN floor(40 + random() * 150)::int
              ELSE floor(60 + 240 * exp(0.6 * gen.rnorm()))::int END,
         CASE WHEN ver = '5.2.0' AND platform = 'android' THEN CASE WHEN random() < 0.75 THEN 1 + floor(random() * 4)::int ELSE 0 END
              WHEN random() < 0.02 THEN 1 ELSE 0 END
  FROM (
    SELECT z.*,
           CASE WHEN z.platform = 'web' THEN NULL
                ELSE (SELECT r.app_version FROM app_releases r
                      WHERE r.platform = z.platform AND r.release_date <= z.dt
                      ORDER BY r.release_date DESC
                      OFFSET CASE WHEN z.u_lag < 0.15 THEN 1 ELSE 0 END LIMIT 1) END AS ver
    FROM (
      SELECT x.client_id, x.platform, x.d1 + floor(random() * (x.d2 - x.d1 + 1))::int AS dt, random() AS u_lag
      FROM (
        SELECT tw.*, gen.rpois(4.2 * activity * decay * (d2 - d1 + 1)::double precision / dim
                               * CASE WHEN platform = 'web' THEN 0.5 ELSE 1 END
                               * CASE WHEN seg = 'mass' THEN 0.9 ELSE 1.15 END) AS n
        FROM gen.tw
      ) x CROSS JOIN LATERAL generate_series(1, x.n)
    ) z
  ) w
  -- в дни сбоя часть клиентов вообще не смогла зайти
  WHERE NOT (ver = '5.2.0' AND platform = 'android' AND random() < 0.3)
  ORDER BY client_id, dt;
END $$;

-- ---------------------------------------------------------------------
-- заявки на кредиты из приложения и отделений
CREATE FUNCTION gen.f_apps_organic() RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  CREATE TABLE gen.apps (
    app_seq serial, client_id int, product_id smallint, channel text, ts timestamp,
    requested numeric, lead_id int);

  INSERT INTO gen.apps (client_id, product_id, channel, ts, requested)
  SELECT client_id, product_id, channel,
         d + (9 + floor(random() * 13)) * interval '1 hour' + floor(random() * 3600) * interval '1 second',
         req
  FROM (
    SELECT x.client_id, p.product_id,
           CASE WHEN p.product_id = 4 THEN 'app' ELSE 'branch' END AS channel,
           x.m + floor(random() * 27)::int AS d,
           CASE WHEN p.product_id = 4
                THEN least(12e6, greatest(1e6, round((4e6 * exp(0.5 * gen.rnorm()))::numeric, -5)))
                ELSE least(80e6, greatest(10e6, round((25e6 * exp(0.5 * gen.rnorm()))::numeric, -6))) END AS req,
           random() AS u, p.prob
    FROM gen.cm x
    JOIN gen.cl c USING (client_id)
    CROSS JOIN LATERAL (VALUES
      (4::smallint, CASE c.seg WHEN 'mass' THEN 0.022 WHEN 'middle' THEN 0.014 ELSE 0.004 END
                    * CASE WHEN c.age < 25 THEN 1.4 ELSE 1 END
                    * CASE WHEN x.m >= '2026-05-01' THEN 1.3 ELSE 1 END),
      (5::smallint, CASE c.seg WHEN 'mass' THEN 0.004 WHEN 'middle' THEN 0.008 ELSE 0.006 END
                    * CASE WHEN c.salary THEN 1.5 ELSE 1 END)
    ) p(product_id, prob)
    WHERE (c.churn_month IS NULL OR x.m < c.churn_month)
      AND x.m >= date_trunc('month', c.activation_date)
  ) z
  WHERE u < prob;
END $$;

-- ---------------------------------------------------------------------
-- решения по заявкам, кредиты, график платежей
CREATE FUNCTION gen.f_loans() RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  CREATE TABLE gen.app_dec AS
  SELECT row_number() OVER (ORDER BY a.ts, a.app_seq)::int AS application_id, a.*,
         least(850, greatest(300, c.score + round(25 * gen.rnorm())))::int AS score_obs,
         c.seg, c.score
  FROM gen.apps a JOIN gen.cl c USING (client_id);

  ALTER TABLE gen.app_dec ADD COLUMN approved boolean, ADD COLUMN decision_ts timestamp,
    ADD COLUMN approved_amount numeric, ADD COLUMN issued boolean, ADD COLUMN issue_date date;

  UPDATE gen.app_dec SET
    approved = score_obs >= CASE product_id WHEN 4 THEN 585 WHEN 5 THEN 625 ELSE 600 END,
    decision_ts = CASE WHEN product_id = 4 THEN ts + (60 + floor(random() * 540)) * interval '1 second'
                       ELSE ts + (1 + floor(random() * 3)) * interval '1 day' END;
  UPDATE gen.app_dec SET
    approved_amount = CASE WHEN approved THEN least(requested, round((requested * (0.6 + 0.4 * random()))::numeric, -5)) END,
    issued = approved AND random() < CASE WHEN product_id = 4 THEN 0.97 ELSE 0.9 END,
    issue_date = CASE WHEN product_id = 4 THEN decision_ts::date ELSE decision_ts::date + floor(random() * 5)::int END;
  UPDATE gen.app_dec SET issued = false WHERE issued AND issue_date > '2026-11-30';

  INSERT INTO loan_applications
  SELECT application_id, client_id, product_id, channel, ts, requested, score_obs,
         CASE WHEN approved THEN 'approved' ELSE 'rejected' END, decision_ts, approved_amount,
         CASE WHEN NOT approved THEN (ARRAY['Низкий скоринговый балл','Высокая долговая нагрузка',
              'Недостаточный подтверждённый доход','Просрочки в кредитной истории'])[gen.pick(ARRAY[45,25,18,12])] END
  FROM gen.app_dec;

  UPDATE gen.apps a SET app_seq = -d.application_id FROM gen.app_dec d WHERE d.app_seq = a.app_seq;

  -- одобренные кредитные карты из телесейлса -> новый счёт
  INSERT INTO accounts
  SELECT 500000 + application_id, client_id, 3, 'UZS', issue_date, NULL, 'active',
         round((CASE seg WHEN 'premium' THEN 40e6 WHEN 'middle' THEN 15e6 ELSE 6e6 END * (0.6 + random() * 0.8) / 500000)::numeric) * 500000, NULL
  FROM gen.app_dec WHERE product_id = 3 AND issued;

  -- кредиты
  CREATE TABLE gen.ln AS
  SELECT row_number() OVER (ORDER BY issue_date, application_id)::int AS loan_id, d.*,
         CASE WHEN product_id = 4 THEN (ARRAY[3,6,9,12])[gen.pick(ARRAY[20,35,20,25])]
              ELSE (ARRAY[12,24,36])[gen.pick(ARRAY[30,40,30])] END AS term,
         CASE WHEN product_id = 4 THEN 48.0 ELSE 28.0 END AS rate,
         random() AS u_def, random() AS u_def2, random() AS u_early, random() AS u_early2
  FROM gen.app_dec d WHERE product_id IN (4, 5) AND issued;

  ALTER TABLE gen.ln ADD COLUMN pay numeric, ADD COLUMN default_at int, ADD COLUMN early_at int;
  UPDATE gen.ln SET
    pay = round((approved_amount * (rate / 1200) / (1 - power(1 + rate / 1200, -term)))::numeric, -2),
    default_at = CASE WHEN u_def < 0.45 / (1 + exp((score - 560) / 35.0)) THEN 2 + floor(u_def2 * (term - 1))::int END;
  UPDATE gen.ln SET early_at = CASE WHEN default_at IS NULL AND u_early < 0.15 THEN 1 + floor(u_early2 * term)::int END;

  CREATE TABLE gen.lp AS
  SELECT l.loan_id, k, (l.issue_date + k * interval '1 month')::date AS due_date,
         CASE WHEN k = l.early_at THEN round((l.approved_amount * (1 - (k - 1)::numeric / l.term) * 1.02), -2) ELSE l.pay END AS due_amount,
         l.default_at, l.score, random() AS u, random() AS u2
  FROM gen.ln l CROSS JOIN LATERAL generate_series(1, l.term) k
  WHERE (l.issue_date + k * interval '1 month')::date <= '2026-11-30'
    AND (l.early_at IS NULL OR k <= l.early_at);

  ALTER TABLE gen.lp ADD COLUMN paid_date date, ADD COLUMN dpd int;
  UPDATE gen.lp SET
    dpd = CASE WHEN default_at IS NOT NULL AND k >= default_at THEN ('2026-11-30'::date - due_date)
               WHEN u < 0.06 + greatest(0, 640 - score) / 800.0 THEN least(60, 1 + floor(-ln(1 - u2) * 7))::int
               ELSE 0 END;
  UPDATE gen.lp SET
    paid_date = CASE WHEN default_at IS NOT NULL AND k >= default_at THEN NULL
                     WHEN dpd > 0 AND due_date + dpd > '2026-11-30' THEN NULL
                     WHEN dpd > 0 THEN due_date + dpd
                     ELSE due_date - floor(u2 * 6)::int END;
  UPDATE gen.lp SET dpd = '2026-11-30'::date - due_date WHERE paid_date IS NULL AND dpd > 0;

  CREATE TABLE gen.ls AS
  SELECT l.loan_id,
         max(p.dpd) FILTER (WHERE p.paid_date IS NULL) AS open_dpd,
         count(p.*) AS n_inst,
         max(p.paid_date) AS last_paid,
         bool_and(p.paid_date IS NOT NULL) AS all_paid
  FROM gen.ln l LEFT JOIN gen.lp p USING (loan_id) GROUP BY l.loan_id;

  INSERT INTO accounts
  SELECT 400000 + l.loan_id, l.client_id, l.product_id, 'UZS', l.issue_date,
         CASE WHEN s.all_paid AND (l.early_at IS NOT NULL OR s.n_inst = l.term) THEN s.last_paid END,
         CASE WHEN s.all_paid AND (l.early_at IS NOT NULL OR s.n_inst = l.term) THEN 'closed' ELSE 'active' END, NULL, NULL
  FROM gen.ln l JOIN gen.ls s USING (loan_id);

  INSERT INTO loans
  SELECT l.loan_id, l.application_id, l.client_id, 400000 + l.loan_id, l.product_id, l.issue_date, l.approved_amount,
         l.term, l.rate, l.pay,
         CASE WHEN s.open_dpd > 180 THEN 'written_off'
              WHEN s.open_dpd > 0 THEN 'overdue'
              WHEN s.all_paid AND (l.early_at IS NOT NULL OR s.n_inst = l.term) THEN 'closed'
              ELSE 'active' END,
         CASE WHEN s.all_paid AND (l.early_at IS NOT NULL OR s.n_inst = l.term) THEN s.last_paid END
  FROM gen.ln l JOIN gen.ls s USING (loan_id);

  INSERT INTO loan_payments
  SELECT row_number() OVER (ORDER BY due_date, loan_id), loan_id, k, due_date, due_amount, paid_date,
         CASE WHEN paid_date IS NULL THEN NULL ELSE due_amount END, dpd
  FROM gen.lp;
END $$;
-- =====================================================================
--  Часть 4. Генератор контакт-центра: операторы, смены, интервалы WFM,
--  телесейлс, входящие звонки с моделью очереди (Erlang C), опросы, жалобы
-- =====================================================================

CREATE FUNCTION gen.f_staff() RETURNS void LANGUAGE plpgsql AS $$
DECLARE rec record; v_d date; v_hire date; v_term date; v_first boolean;
BEGIN
  CREATE TABLE gen.shift_t (tmpl text PRIMARY KEY, st interval, dur interval, lunch interval);
  INSERT INTO gen.shift_t VALUES
   ('Утро','07:00','9 hours','04:00'), ('День','08:00','9 hours','04:30'), ('Поздний','10:00','9 hours','04:00'),
   ('Вечер','13:00','9 hours','03:30'), ('Поздний вечер','15:00','9 hours','04:00'), ('Ночь','23:00','9 hours','04:00'),
   ('Продажи','09:00','9 hours','04:00');

  -- «места» в штатном расписании; ставки добавляются по мере роста базы клиентов
  CREATE TABLE gen.seat (seat_id serial PRIMARY KEY, team text, tmpl text, s_start date);
  INSERT INTO gen.seat (team, tmpl, s_start)
  SELECT 'Входящая линия', v.vt, v.vd::date FROM (VALUES
    ('Утро','2025-01-01',3),('День','2025-01-01',3),('Поздний','2025-01-01',2),('Вечер','2025-01-01',2),
    ('Поздний вечер','2025-01-01',3),('Ночь','2025-01-01',3),
    ('Утро','2025-04-01',1),('День','2025-04-01',1),('Поздний вечер','2025-04-01',1),('Вечер','2025-04-01',1),
    ('Утро','2025-08-15',1),('День','2025-08-15',1),('Поздний','2025-08-15',1),('Поздний вечер','2025-08-15',1),
    ('Утро','2025-10-01',1),('День','2025-10-01',1),('Вечер','2025-10-01',1),('Поздний вечер','2025-10-01',1),('Ночь','2025-10-01',1),
    ('Утро','2026-01-15',1),('День','2026-01-15',1),('Поздний','2026-01-15',1),('Поздний вечер','2026-01-15',1),
    ('Утро','2026-04-15',1),('День','2026-04-15',1),('Вечер','2026-04-15',1),('Поздний','2026-04-15',1),
    ('Утро','2026-07-01',1),('День','2026-07-01',1),('Поздний вечер','2026-07-01',1),('Поздний','2026-07-01',1),
    ('Вечер','2026-10-01',1)
  ) v(vt, vd, vn) CROSS JOIN LATERAL generate_series(1, v.vn);
  INSERT INTO gen.seat (team, tmpl, s_start)
  SELECT 'Телесейлс', 'Продажи', v.vd::date FROM (VALUES ('2025-01-01',5),('2025-10-01',1),('2026-06-01',1)) v(vd, vn)
  CROSS JOIN LATERAL generate_series(1, v.vn);

  CREATE TABLE gen.op (seat_id int, team text, tmpl text, hire date, term date, female boolean);
  FOR rec IN SELECT * FROM gen.seat ORDER BY seat_id LOOP
    v_d := rec.s_start; v_first := true;
    WHILE v_d <= '2026-11-30' LOOP
      v_hire := CASE WHEN v_first AND rec.s_start = '2025-01-01' THEN v_d - (20 + floor(random() * 700))::int
                     ELSE v_d - floor(random() * 10)::int END;
      v_term := v_hire + (60 + floor(-ln(1 - random()) * CASE WHEN rec.team = 'Телесейлс' THEN 300 ELSE 480 END))::int;
      IF v_first AND rec.s_start = '2025-01-01' AND v_term < '2025-02-01' THEN
        v_term := '2025-02-01'::date + floor(random() * 300)::int;
      END IF;
      INSERT INTO gen.op VALUES (rec.seat_id, rec.team, rec.tmpl, v_hire,
                                 CASE WHEN v_term <= '2026-11-30' THEN v_term END, random() < 0.55);
      EXIT WHEN v_term > '2026-11-30';
      v_d := v_term + (10 + floor(random() * 30))::int;
      v_first := false;
    END LOOP;
  END LOOP;

  INSERT INTO operators VALUES
   (1,'SUP-01','Нигора Рашидова','Входящая линия','supervisor',NULL,NULL,'2021-03-15',NULL),
   (2,'SUP-02','Бахтиёр Каримов','Входящая линия','supervisor',NULL,NULL,'2020-09-01',NULL),
   (3,'SUP-03','Феруза Алиева','Входящая линия','supervisor',NULL,NULL,'2022-06-20',NULL),
   (4,'SUP-04','Шерзод Юлдашев','Телесейлс','supervisor',NULL,NULL,'2021-11-08',NULL);

  INSERT INTO operators
  SELECT 4 + rn, 'OP-' || (1000 + rn),
         CASE WHEN female
              THEN (ARRAY['Малика','Дилноза','Нодира','Камола','Зарина','Мадина','Гулнора','Нилуфар','Шахноза','Севара','Лола','Умида'])[1 + floor(random() * 12)::int]
                   || ' ' || (ARRAY['Каримова','Рахимова','Юсупова','Абдуллаева','Турсунова','Назарова','Исмоилова','Хасанова','Алимова','Султанова','Мирзаева','Сафарова'])[1 + floor(random() * 12)::int]
              ELSE (ARRAY['Азиз','Дилшод','Жасур','Шахзод','Сардор','Бехзод','Улугбек','Отабек','Фаррух','Санжар','Тимур','Акмал'])[1 + floor(random() * 12)::int]
                   || ' ' || (ARRAY['Каримов','Рахимов','Юсупов','Абдуллаев','Турсунов','Назаров','Исмоилов','Хасанов','Алимов','Султанов','Мирзаев','Сафаров'])[1 + floor(random() * 12)::int]
         END,
         team, 'operator',
         CASE WHEN team = 'Телесейлс' THEN 4 WHEN tmpl IN ('Утро','Ночь') THEN 1 WHEN tmpl IN ('День','Поздний') THEN 2 ELSE 3 END,
         tmpl, hire, term
  FROM (SELECT row_number() OVER (ORDER BY hire, seat_id) AS rn, * FROM gen.op) o;

  -- тестовая учётная запись (ловушка)
  INSERT INTO operators SELECT max(operator_id) + 1, 'TEST-OP', 'Тестовый оператор', 'Входящая линия', 'operator', 1, 'День', '2025-03-01', NULL FROM operators;

  ALTER TABLE gen.op ADD COLUMN operator_id smallint;
  UPDATE gen.op o SET operator_id = x.operator_id
  FROM (SELECT row_number() OVER (ORDER BY hire, seat_id) AS rn, seat_id, hire FROM gen.op) r
  JOIN operators x ON x.operator_code = 'OP-' || (1000 + r.rn)
  WHERE r.seat_id = o.seat_id AND r.hire = o.hire;

  -- отпуска: 14 дней в году
  CREATE TABLE gen.vac AS
  SELECT operator_id, (y || '-01-01')::date + floor(random() * 340)::int AS v_start
  FROM gen.op CROSS JOIN (VALUES (2025), (2026)) v(y);

  INSERT INTO operator_shifts
  SELECT row_number() OVER (ORDER BY dt, operator_id), operator_id, dt, ss, se,
         CASE WHEN absent IS NULL THEN ss + CASE WHEN u_late < 0.07 THEN (5 + floor(random() * 30)) * interval '1 minute'
                                             ELSE -floor(random() * 8) * interval '1 minute' END END,
         CASE WHEN absent IS NULL THEN se + CASE WHEN u_early < 0.04 THEN -(10 + floor(random() * 50)) * interval '1 minute'
                                             ELSE floor(random() * 10) * interval '1 minute' END END,
         absent
  FROM (
    SELECT o.operator_id, d::date AS dt, d + t.st AS ss, d + t.st + t.dur AS se,
           CASE WHEN random() < 0.035 THEN 'Больничный' WHEN random() < 0.012 THEN 'Отгул' END AS absent,
           random() AS u_late, random() AS u_early
    FROM gen.op o
    JOIN gen.shift_t t ON t.tmpl = o.tmpl
    CROSS JOIN LATERAL generate_series(greatest(o.hire, '2025-01-01'), least(coalesce(o.term - 1, '2026-11-30'), '2026-11-30'), interval '1 day') d
    JOIN calendar c ON c.dt = d::date
    WHERE CASE WHEN o.team = 'Телесейлс' THEN c.day_of_week <= 5 AND NOT c.is_holiday
               ELSE ((d::date - '2025-01-06'::date) + o.seat_id) % 7 NOT IN (5, 6) END
      AND NOT EXISTS (SELECT 1 FROM gen.vac v WHERE v.operator_id = o.operator_id AND d::date BETWEEN v.v_start AND v.v_start + 13)
  ) z;
END $$;

-- ---------------------------------------------------------------------
-- 30-минутные интервалы: время в системе, перерывы, обучение
CREATE FUNCTION gen.f_intervals(p_month date) RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  CREATE TABLE IF NOT EXISTS gen.ivl (operator_id smallint, iv timestamp, logged int, brk int, trn int);
  INSERT INTO gen.ivl
  SELECT operator_id, iv, logged, brk, least(trn, logged - brk)
  FROM (
    SELECT z.operator_id, z.iv, z.logged,
           least(z.logged,
                 gen.ov(greatest(z.l1, z.actual_login), least(z.l1 + interval '1 hour', z.actual_logout), z.iv, z.iv + interval '30 min')
               + gen.ov(greatest(z.b1, z.actual_login), least(z.b1 + interval '15 min', z.actual_logout), z.iv, z.iv + interval '30 min')
               + gen.ov(greatest(z.b2, z.actual_login), least(z.b2 + interval '15 min', z.actual_logout), z.iv, z.iv + interval '30 min')) AS brk,
           CASE WHEN z.trn_start IS NULL THEN 0
                ELSE gen.ov(greatest(z.trn_start, z.actual_login), least(z.trn_end, z.actual_logout), z.iv, z.iv + interval '30 min') END AS trn
    FROM (
      SELECT s.operator_id, s.actual_login, s.actual_logout, iv,
             gen.ov(s.actual_login, s.actual_logout, iv, iv + interval '30 min') AS logged,
             s.scheduled_start + t.lunch + (s.operator_id % 3) * interval '30 min' AS l1,
             s.scheduled_start + interval '2 hours' + (s.operator_id % 3) * interval '15 min' AS b1,
             s.scheduled_start + interval '6 hours 30 min' + (s.operator_id % 3) * interval '15 min' AS b2,
             CASE WHEN o.team = 'Телесейлс' AND c.day_of_week = 5 THEN s.shift_date + time '16:00'
                  WHEN o.team = 'Входящая линия' AND c.day_of_week = 2 AND extract(day FROM s.shift_date) BETWEEN 8 AND 14
                       AND o.shift_template IN ('День','Поздний','Утро') THEN s.shift_date + time '14:00' END AS trn_start,
             CASE WHEN o.team = 'Телесейлс' AND c.day_of_week = 5 THEN s.shift_date + time '17:00'
                  ELSE s.shift_date + time '16:00' END AS trn_end
      FROM operator_shifts s
      JOIN operators o USING (operator_id)
      JOIN gen.shift_t t ON t.tmpl = o.shift_template
      JOIN calendar c ON c.dt = s.shift_date
      CROSS JOIN LATERAL generate_series(date_bin('30 minutes', s.actual_login, '2000-01-01'), s.actual_logout, interval '30 min') iv
      WHERE s.shift_date >= p_month AND s.shift_date < p_month + interval '1 month' AND s.actual_login IS NOT NULL
    ) z
  ) q
  WHERE logged > 0;
END $$;

-- ---------------------------------------------------------------------
CREATE FUNCTION gen.f_campaigns() RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  INSERT INTO campaigns VALUES
   (1,'Кредитная карта: предодобренный лимит',3,'middle и premium без кредитной карты, скоринг от 600','2025-01-06',NULL),
   (2,'Микрозайм: персональный оффер',4,'mass, скоринг от 600','2025-01-06',NULL),
   (3,'Депозит: продление срока',7,'клиенты с депозитом, срок которого истекает','2025-02-03',NULL),
   (4,'Реактивация «спящих» клиентов',1,'снижение активности по карте за последние 2 месяца','2025-04-07',NULL),
   (5,'Потребкредит для зарплатных клиентов',5,'зарплатные клиенты middle и premium','2025-03-03','2026-06-30'),
   (6,'Страхование карты',8,'активные держатели карт','2025-05-05','2025-12-31'),
   (7,'Апгрейд до карты Gold',2,'middle с тратами выше среднего','2025-06-02',NULL),
   (8,'Кредитная карта: повторное предложение',3,'без кредитной карты, скоринг 600–700','2026-02-02',NULL),
   (9,'Микрозайм: повторный клиент',4,'скоринг от 620','2025-09-01',NULL),
   (10,'Депозит «Новогодний»',7,'клиенты с депозитом и premium','2025-12-01','2026-01-31');

  -- рабочие дни телесейлса и операторы на смене
  CREATE TABLE gen.ts_ops AS
  SELECT s.shift_date AS dt, s.operator_id, row_number() OVER (PARTITION BY s.shift_date ORDER BY s.operator_id) AS rn,
         count(*) OVER (PARTITION BY s.shift_date) AS cnt
  FROM operator_shifts s JOIN operators o USING (operator_id)
  WHERE o.team = 'Телесейлс' AND s.actual_login IS NOT NULL;
  CREATE INDEX ON gen.ts_ops (dt, rn);

  CREATE TABLE gen.ts_days AS
  SELECT dt, row_number() OVER (ORDER BY dt)::int AS idx FROM (SELECT DISTINCT dt FROM gen.ts_ops) d;
  CREATE INDEX ON gen.ts_days (dt);
  CREATE INDEX ON gen.ts_days (idx);

  CREATE TABLE gen.outb (campaign_id smallint, lead_id int, client_id int, operator_id smallint, ts timestamp,
                         ring int, talk int, hold int, acw int, result text);
  CREATE TABLE gen.sales (lead_id int, client_id int, product_id smallint, dt date, seg text);
END $$;

-- ---------------------------------------------------------------------
CREATE FUNCTION gen.f_outbound(p_month date) RETURNS void LANGUAGE plpgsql AS $$
DECLARE v_end date := (p_month + interval '1 month' - interval '1 day')::date; v_off int;
BEGIN
  SELECT coalesce(max(lead_id), 0) INTO v_off FROM campaign_leads;
  DROP TABLE IF EXISTS gen.ld;

  CREATE TABLE gen.ld AS
  WITH alive AS (
    SELECT c.* FROM gen.cl c
    WHERE c.activation_date < p_month AND (c.churn_month IS NULL OR c.churn_month >= p_month)
  ), elig AS (
    SELECT k.campaign_id, a.client_id, a.seg, a.svc_problem,
           CASE WHEN k.campaign_id = 4 AND a.churn_month BETWEEN p_month AND p_month + interval '2 months'
                THEN random() * 0.25 ELSE random() END AS prio
    FROM campaigns k
    JOIN alive a ON CASE k.campaign_id
        WHEN 1 THEN a.seg IN ('middle','premium') AND (a.cc_open IS NULL OR a.cc_open > p_month) AND a.score >= 600
        WHEN 2 THEN a.seg = 'mass' AND a.score >= 600
        WHEN 3 THEN EXISTS (SELECT 1 FROM accounts x WHERE x.client_id = a.client_id AND x.product_id = 7
                            AND x.open_date + 365 BETWEEN p_month AND v_end)
        WHEN 4 THEN true
        WHEN 5 THEN a.salary AND a.seg IN ('middle','premium')
        WHEN 6 THEN true
        WHEN 7 THEN a.seg = 'middle' AND NOT a.gold AND a.spend_level > 3
        WHEN 8 THEN a.cc_open IS NULL AND a.score BETWEEN 600 AND 700
        WHEN 9 THEN a.score >= 620
        WHEN 10 THEN a.dep_open IS NOT NULL OR a.seg = 'premium' END
    WHERE k.start_date <= v_end AND (k.end_date IS NULL OR k.end_date >= p_month)
  ), ranked AS (
    SELECT e.*, row_number() OVER (PARTITION BY campaign_id ORDER BY prio) AS rk
    FROM elig e
  )
  SELECT r.campaign_id, r.client_id, r.seg, r.svc_problem,
         (SELECT array_agg(c.dt ORDER BY c.dt) FROM calendar c
          WHERE c.dt BETWEEN p_month AND v_end AND c.day_of_week = 1) AS mondays,
         random() u_w, random() u_nc, random() u_s1, random() u1, random() u2, random() u3,
         random() c2, random() c3, random() u_o
  FROM ranked r
  WHERE r.rk <= CASE r.campaign_id WHEN 1 THEN 1800 WHEN 2 THEN 2400 WHEN 3 THEN 100000 WHEN 4 THEN 1500
                                   WHEN 5 THEN 1000 WHEN 6 THEN 1500 WHEN 7 THEN 700 WHEN 8 THEN 1000
                                   WHEN 9 THEN 1100 ELSE 2000 END;

  ALTER TABLE gen.ld ADD COLUMN lead_id int, ADD COLUMN loaded date, ADD COLUMN p_rpc float, ADD COLUMN p_agree float,
    ADD COLUMN r1 text, ADD COLUMN r2 text, ADD COLUMN r3 text, ADD COLUMN d1 int, ADD COLUMN status text;

  UPDATE gen.ld l SET
    lead_id = v_off + q.rn,
    loaded = l.mondays[1 + floor(l.u_w * array_length(l.mondays, 1))::int],
    p_rpc = CASE WHEN l.campaign_id = 4 THEN 0.22 WHEN l.seg = 'premium' THEN 0.40 ELSE 0.34 END,
    p_agree = CASE l.campaign_id WHEN 1 THEN 0.16 WHEN 2 THEN 0.13 WHEN 3 THEN 0.42 WHEN 4 THEN 0.10 WHEN 5 THEN 0.12
                                 WHEN 6 THEN 0.09 WHEN 7 THEN 0.20 WHEN 8 THEN 0.08 WHEN 9 THEN 0.18 ELSE 0.30 END
              * CASE WHEN l.seg = 'premium' THEN 1.2 ELSE 1 END * CASE WHEN l.svc_problem THEN 0.6 ELSE 1 END
  FROM (SELECT campaign_id, client_id, row_number() OVER (ORDER BY campaign_id, client_id) rn FROM gen.ld) q
  WHERE q.campaign_id = l.campaign_id AND q.client_id = l.client_id;

  -- исходы попыток дозвона
  UPDATE gen.ld SET
    r1 = CASE WHEN u_nc < 0.06 THEN NULL
              WHEN u1 < p_rpc THEN 'rpc' WHEN u1 < p_rpc + 0.04 THEN 'wrong_person' WHEN u1 < p_rpc + 0.12 THEN 'busy' ELSE 'no_answer' END;
  UPDATE gen.ld SET
    r2 = CASE WHEN r1 IN ('busy','no_answer') AND c2 < 0.7 THEN
              CASE WHEN u2 < p_rpc THEN 'rpc' WHEN u2 < p_rpc + 0.04 THEN 'wrong_person' WHEN u2 < p_rpc + 0.12 THEN 'busy' ELSE 'no_answer' END END;
  UPDATE gen.ld SET
    r3 = CASE WHEN r2 IN ('busy','no_answer') AND c3 < 0.5 THEN
              CASE WHEN u3 < p_rpc THEN 'rpc' WHEN u3 < p_rpc + 0.04 THEN 'wrong_person' WHEN u3 < p_rpc + 0.12 THEN 'busy' ELSE 'no_answer' END END;
  UPDATE gen.ld SET status = CASE
      WHEN r1 IS NULL THEN 'not_called'
      WHEN 'rpc' IN (r1, coalesce(r2,''), coalesce(r3,'')) THEN
           CASE WHEN u_o < p_agree THEN 'agreed' WHEN u_o < p_agree + 0.62 THEN 'refused' ELSE 'callback' END
      WHEN 'wrong_person' IN (r1, coalesce(r2,''), coalesce(r3,'')) THEN 'wrong_person'
      ELSE 'no_contact' END;

  -- звонки по попыткам
  DROP TABLE IF EXISTS gen.att;
  CREATE TABLE gen.att AS
  SELECT l.lead_id, l.campaign_id, l.client_id, l.status, a.k, a.res,
         d.dt + (8 + gen.pick(CASE WHEN a.k = 1 THEN ARRAY[22,20,18,12,3,9,7,5,4]::float[] ELSE ARRAY[12,12,12,11,3,12,12,11,10]::float[] END)) * interval '1 hour'
              + floor(random() * 3540) * interval '1 second' AS ts,
         d.dt
  FROM gen.ld l
  CROSS JOIN LATERAL (VALUES (1, l.r1), (2, l.r2), (3, l.r3)) a(k, res)
  JOIN gen.ts_days d0 ON d0.dt = (SELECT min(x.dt) FROM gen.ts_days x WHERE x.dt >= l.loaded)
  JOIN gen.ts_days d ON d.idx = d0.idx + (a.k - 1) * 2 + CASE WHEN l.u_s1 < 0.3 THEN 1 ELSE 0 END
  WHERE a.res IS NOT NULL AND d.dt <= '2026-11-30';

  INSERT INTO gen.outb
  SELECT t.campaign_id, t.lead_id, t.client_id, o.operator_id, t.ts,
         CASE t.res WHEN 'no_answer' THEN 30 + floor(random() * 16) WHEN 'busy' THEN 3 + floor(random() * 5) ELSE 5 + floor(random() * 16) END,
         CASE WHEN t.res = 'wrong_person' THEN 15 + floor(random() * 30)
              WHEN t.res = 'rpc' AND t.status = 'agreed' THEN least(1800, 420 * exp(0.35 * gen.rnorm()))
              WHEN t.res = 'rpc' AND t.status = 'callback' THEN least(1200, 180 * exp(0.4 * gen.rnorm()))
              WHEN t.res = 'rpc' THEN least(1200, 150 * exp(0.5 * gen.rnorm())) ELSE 0 END,
         CASE WHEN t.res = 'rpc' AND t.status = 'agreed' AND random() < 0.4 THEN 20 + floor(random() * 70) ELSE 0 END,
         CASE WHEN t.res = 'rpc' AND t.status = 'agreed' THEN 120 + floor(random() * 120)
              WHEN t.res = 'rpc' THEN 40 + floor(random() * 50) ELSE 10 + floor(random() * 11) END,
         t.res
  FROM (SELECT t.*, 1 + floor(random() * 1000)::int AS u_op FROM gen.att t) t
  JOIN (SELECT DISTINCT dt, cnt FROM gen.ts_ops) c ON c.dt = t.dt
  JOIN gen.ts_ops o ON o.dt = t.dt AND o.rn = 1 + (t.u_op % c.cnt);

  INSERT INTO campaign_leads (lead_id, campaign_id, client_id, loaded_date, attempts, last_attempt_ts, lead_status)
  SELECT l.lead_id, l.campaign_id, l.client_id, l.loaded,
         coalesce(x.n, 0), x.last_ts,
         CASE WHEN x.n IS NULL THEN 'not_called' ELSE l.status END
  FROM gen.ld l
  LEFT JOIN (SELECT lead_id, count(*) n, max(ts) last_ts FROM gen.att GROUP BY lead_id) x USING (lead_id);

  -- согласия: кредитные продукты -> заявка, остальные -> новый счёт
  INSERT INTO gen.apps (client_id, product_id, channel, ts, requested, lead_id)
  SELECT l.client_id, k.product_id, 'telesales', x.last_ts + interval '10 minutes',
         CASE k.product_id WHEN 4 THEN least(12e6, greatest(1e6, round((5e6 * exp(0.4 * gen.rnorm()))::numeric, -5)))
                           WHEN 5 THEN least(80e6, greatest(10e6, round((30e6 * exp(0.4 * gen.rnorm()))::numeric, -6)))
                           ELSE round((12e6 * exp(0.4 * gen.rnorm()))::numeric, -6) END,
         l.lead_id
  FROM gen.ld l JOIN campaigns k USING (campaign_id)
  JOIN (SELECT lead_id, max(ts) last_ts FROM gen.att GROUP BY lead_id) x USING (lead_id)
  WHERE l.status = 'agreed' AND k.product_id IN (3, 4, 5)
    AND NOT (k.product_id = 3 AND EXISTS (SELECT 1 FROM gen.apps p WHERE p.client_id = l.client_id AND p.product_id = 3));

  INSERT INTO gen.sales
  SELECT l.lead_id, l.client_id, k.product_id, x.last_ts::date + 1, l.seg
  FROM gen.ld l JOIN campaigns k USING (campaign_id)
  JOIN (SELECT lead_id, max(ts) last_ts FROM gen.att GROUP BY lead_id) x USING (lead_id)
  WHERE l.status = 'agreed' AND k.product_id IN (2, 7, 8) AND x.last_ts::date + 1 <= '2026-11-30';
END $$;

-- новые счета по продажам телесейлса
CREATE FUNCTION gen.f_sales_accounts() RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  INSERT INTO accounts
  SELECT 600000 + s.lead_id, s.client_id, s.product_id, 'UZS', s.dt,
         CASE WHEN c.churn_month IS NOT NULL THEN least(coalesce(c.closed_date, '2026-11-30'), c.churn_month + 20) END,
         CASE WHEN c.churn_month IS NOT NULL THEN 'closed' ELSE 'active' END,
         NULL,
         CASE WHEN s.product_id = 7 THEN round((CASE s.seg WHEN 'premium' THEN 90e6 WHEN 'middle' THEN 20e6 ELSE 5e6 END * exp(0.5 * gen.rnorm()))::numeric, -5) END
  FROM gen.sales s JOIN gen.cl c USING (client_id)
  WHERE c.churn_month IS NULL OR s.dt < c.churn_month;

  UPDATE campaign_leads l SET new_account_id = 600000 + l.lead_id
  WHERE EXISTS (SELECT 1 FROM accounts a WHERE a.account_id = 600000 + l.lead_id);

  UPDATE campaign_leads l SET application_id = d.application_id
  FROM gen.app_dec d WHERE d.lead_id = l.lead_id;
END $$;

-- ---------------------------------------------------------------------
-- входящие обращения: базовые, волны (сбой, тарифы, акция), повторные, неидентифицированные
CREATE FUNCTION gen.f_arrivals_setup() RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  CREATE TABLE gen.days AS
  SELECT dt, w, sum(w) OVER (ORDER BY dt) - w AS c0, sum(w) OVER (ORDER BY dt) AS c1
  FROM (
    SELECT c.dt,
           (ARRAY[1.3,1.1,1.0,1.0,0.95,0.7,0.55])[c.day_of_week]
           * CASE WHEN c.is_holiday THEN 0.5 WHEN lag(c.is_holiday) OVER (ORDER BY c.dt) THEN 1.2 ELSE 1 END AS w
    FROM calendar c
  ) q;
  CREATE INDEX ON gen.days (c0);
  CREATE INDEX ON gen.days (dt);

  CREATE TABLE gen.inb (client_id int, topic_id smallint, ts timestamp, kind text,
                        is_ivr boolean, talk int, hold int, acw int, patience int);
END $$;

CREATE FUNCTION gen.f_arrivals(p_month date) RETURNS void LANGUAGE plpgsql AS $$
DECLARE v_end date := (p_month + interval '1 month' - interval '1 day')::date; v_n int;
BEGIN
  PERFORM gen.f_window(p_month);
  DROP TABLE IF EXISTS gen.iss;

  CREATE TABLE gen.iss AS
  WITH fl AS (
    SELECT tw.*,
      EXISTS (SELECT 1 FROM accounts a WHERE a.client_id = tw.client_id AND a.product_id IN (4, 5)
              AND a.open_date <= v_end AND (a.close_date IS NULL OR a.close_date >= p_month)) AS has_loan,
      EXISTS (SELECT 1 FROM accounts a WHERE a.client_id = tw.client_id AND a.product_id IN (6, 7)
              AND a.open_date <= v_end AND (a.close_date IS NULL OR a.close_date >= p_month)) AS has_dep
    FROM gen.tw
  ), src AS (
    -- базовые обращения
    SELECT client_id, d1, d2, 'base' AS kind, svc_problem, has_loan, has_dep, NULL::int AS fixed_topic,
           gen.rpois(0.85 * (d2 - d1 + 1)::float / dim
                     * CASE WHEN svc_problem THEN 2.2 ELSE 1 END
                     * CASE WHEN decay < 1 THEN 1.4 ELSE 1 END
                     * CASE WHEN seg = 'premium' THEN 1.2 ELSE 1 END
                     * CASE WHEN t <= 1 THEN 1.3 ELSE 1 END) AS n
    FROM fl
    UNION ALL  -- сбой приложения Android 5.2.0
    SELECT client_id, greatest(d1, '2026-03-10'), least(d2, '2026-03-23'), 'wave', svc_problem, has_loan, has_dep, 2,
           gen.rpois(0.45)
    FROM fl WHERE platform = 'android' AND p_month = '2026-03-01' AND d2 >= '2026-03-10' AND d1 <= '2026-03-23'
    UNION ALL  -- введение платы за карту Classic
    SELECT client_id, d1, least(d2, p_month + 19), 'wave', svc_problem, has_loan, has_dep, 4,
           gen.rpois(CASE p_month WHEN '2026-04-01' THEN 0.35 WHEN '2026-05-01' THEN 0.1 WHEN '2026-08-01' THEN 0.08 ELSE 0 END)
    FROM fl WHERE NOT gold AND NOT salary AND p_month IN ('2026-04-01','2026-05-01','2026-08-01') AND least(d2, p_month + 19) >= d1
    UNION ALL  -- вопросы по акции кешбэка
    SELECT client_id, d1, d2, 'wave', svc_problem, has_loan, has_dep, 9, gen.rpois(0.25)
    FROM fl WHERE channel_id = 6 AND t BETWEEN 1 AND 3
    UNION ALL  -- снижение ставок по депозитам
    SELECT client_id, d1, d2, 'wave', svc_problem, has_loan, has_dep, 7, gen.rpois(0.2)
    FROM fl WHERE has_dep AND p_month = '2026-02-01'
  )
  SELECT s.*, x.dt AS day
  FROM src s
  CROSS JOIN LATERAL generate_series(1, s.n) g
  CROSS JOIN LATERAL (SELECT random() + 0 * g AS u) r
  CROSS JOIN LATERAL (
    SELECT d.dt FROM gen.days d
    WHERE d.c0 <= (SELECT a.c0 FROM gen.days a WHERE a.dt = s.d1)
                  + r.u * ((SELECT b.c1 FROM gen.days b WHERE b.dt = s.d2) - (SELECT a.c0 FROM gen.days a WHERE a.dt = s.d1))
    ORDER BY d.c0 DESC LIMIT 1) x
  WHERE s.n > 0;

  SELECT count(*) INTO v_n FROM gen.iss;

  DROP TABLE IF EXISTS gen.iss2;
  CREATE TABLE gen.iss2 AS
  SELECT i.client_id, i.kind, i.svc_problem,
         coalesce(i.fixed_topic,
                  gen.pick(ARRAY[8, 6, 12 + CASE WHEN i.svc_problem THEN 4 ELSE 0 END, 6,
                                 6 + CASE WHEN i.has_loan THEN 5 ELSE 0 END, 4 + CASE WHEN i.has_loan THEN 12 ELSE 0 END,
                                 3 + CASE WHEN i.has_dep THEN 6 ELSE 0 END, 9, 4,
                                 3 + CASE WHEN i.svc_problem THEN 3 ELSE 0 END, 3, 8]::float[])) AS topic_id,
         i.day + (gen.pick(ARRAY[0.6,0.4,0.3,0.3,0.3,0.5,1.0,2.2,4.5,7.2,8.4,8.5,8.0,7.9,7.4,7.0,6.6,6.3,5.6,4.6,3.6,2.6,1.7,1.0]) - 1) * interval '1 hour'
               + floor(random() * 3600) * interval '1 second' AS ts
  FROM gen.iss i
  UNION ALL
  -- неидентифицированные звонящие (не клиенты или звонят с чужого номера)
  SELECT NULL, 'nonclient', false,
         (ARRAY[5,7,12,1,3,8])[gen.pick(ARRAY[30,12,25,8,10,15])],
         x.dt + (gen.pick(ARRAY[0.6,0.4,0.3,0.3,0.3,0.5,1.0,2.2,4.5,7.2,8.4,8.5,8.0,7.9,7.4,7.0,6.6,6.3,5.6,4.6,3.6,2.6,1.7,1.0]) - 1) * interval '1 hour'
               + floor(random() * 3600) * interval '1 second'
  FROM generate_series(1, (v_n * 0.18 + 60 * (v_end - p_month + 1))::int) g
  CROSS JOIN LATERAL (SELECT random() + 0 * g AS u) r
  CROSS JOIN LATERAL (
    SELECT d.dt FROM gen.days d
    WHERE d.c0 <= (SELECT a.c0 FROM gen.days a WHERE a.dt = p_month)
                  + r.u * ((SELECT b.c1 FROM gen.days b WHERE b.dt = v_end) - (SELECT a.c0 FROM gen.days a WHERE a.dt = p_month))
    ORDER BY d.c0 DESC LIMIT 1) x;

  -- повторные звонки по нерешённому вопросу (до 3 повторов)
  DROP TABLE IF EXISTS gen.iss3;
  CREATE TABLE gen.iss3 AS
  SELECT i.*,
         least(0.75, (ARRAY[0.10,0.12,0.14,0.18,0.10,0.20,0.07,0.03,0.16,0.30,0.25,0.08])[i.topic_id]
               * CASE WHEN i.kind = 'wave' AND i.topic_id = 2 THEN 3.5 WHEN i.kind = 'wave' AND i.topic_id = 4 THEN 1.4 ELSE 1 END
               * CASE WHEN i.svc_problem THEN 2 ELSE 1 END
               * CASE WHEN i.kind = 'nonclient' THEN 0.4 ELSE 1 END) AS p,
         random() AS u1, random() AS u2, random() AS u3
  FROM gen.iss2 i;

  INSERT INTO gen.inb
  WITH RECURSIVE rep AS (
    SELECT client_id, topic_id, ts, kind, p, 0 AS k, ARRAY[u1, u2, u3] AS us FROM gen.iss3
    UNION ALL
    SELECT r.client_id, r.topic_id,
           CASE WHEN g.gap < 0.5 THEN r.ts + (20 + floor(random() * 200)) * interval '1 minute'
                ELSE (r.ts::date + round(g.gap)::int)
                     + (gen.pick(ARRAY[0.2,0.1,0.1,0.1,0.1,0.2,0.5,1.5,4,7,8.5,8.5,8,7.9,7.4,7,6.6,6.3,5.6,4.6,3.6,2.6,1.7,0.8]) - 1) * interval '1 hour'
                     + floor(random() * 3600) * interval '1 second' END,
           'repeat', r.p, r.k + 1, r.us
    FROM rep r
    CROSS JOIN LATERAL (SELECT CASE WHEN v < 0.55 THEN 0.03 + v2 * 2 WHEN v < 0.85 THEN 2 + v2 * 4 ELSE 6 + v2 * 8 END AS gap
                        FROM (SELECT random() + 0 * r.k AS v, random() + 0 * r.k AS v2) q) g
    WHERE r.k < 3 AND r.us[r.k + 1] < r.p * power(0.5, r.k)
  )
  SELECT client_id, topic_id, ts, kind,
         topic_id = 8 AND random() < 0.35,
         least(3600, (ARRAY[140,160,190,200,260,230,210,90,150,300,330,140])[topic_id] * exp(0.5 * gen.rnorm()))::int,
         CASE WHEN random() < CASE WHEN topic_id IN (5, 6, 11) THEN 0.6 ELSE 0.45 END
              THEN least(600, 35 * exp(0.7 * gen.rnorm()))::int ELSE 0 END,
         (35 * exp(0.4 * gen.rnorm())
          + CASE WHEN ts BETWEEN '2026-06-15' AND '2026-07-19' THEN 30 WHEN ts >= '2026-07-20' THEN 10 ELSE 0 END)::int,
         CASE WHEN random() < 0.015 THEN floor(random() * 4) ELSE 3 + floor(-ln(1 - random()) * 170) END::int
  FROM rep;
END $$;

-- длительности, IVR и терпение звонящих
CREATE FUNCTION gen.f_arrivals_finish() RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  DELETE FROM gen.inb WHERE ts >= '2026-12-01';
  CREATE INDEX ON gen.inb (ts);
END $$;

-- ---------------------------------------------------------------------
-- очередь: Erlang C по 30-минутным интервалам, распределение по операторам
CREATE FUNCTION gen.f_queue(p_month date) RETURNS void LANGUAGE plpgsql AS $$
DECLARE v_next date := (p_month + interval '1 month')::date; v_off bigint;
BEGIN
  SELECT coalesce(max(call_id), 0) INTO v_off FROM calls;

  DROP TABLE IF EXISTS gen.ag;
  CREATE TABLE gen.ag AS
  SELECT i.iv, i.operator_id, i.logged - i.brk - i.trn AS avail, o.hire_date
  FROM gen.ivl i JOIN operators o USING (operator_id)
  WHERE o.team = 'Входящая линия' AND i.iv >= p_month AND i.iv < v_next;

  DROP TABLE IF EXISTS gen.agr;
  CREATE TABLE gen.agr AS
  SELECT iv, operator_id, hire_date,
         row_number() OVER (PARTITION BY iv ORDER BY random()) AS rk,
         count(*) OVER (PARTITION BY iv) AS cnt
  FROM gen.ag WHERE avail >= 600;
  CREATE INDEX ON gen.agr (iv, rk);

  DROP TABLE IF EXISTS gen.q;
  CREATE TABLE gen.q AS
  WITH c AS (
    SELECT b.*, date_bin('30 minutes', b.ts, '2000-01-01') AS iv FROM gen.inb b
    WHERE b.ts >= p_month AND b.ts < v_next AND NOT b.is_ivr
  ), lvl AS (
    SELECT c.iv, count(*) AS offered, sum(c.talk + c.hold + c.acw)::float AS work,
           coalesce((SELECT round(sum(a.avail) / 1800.0) FROM gen.ag a WHERE a.iv = c.iv), 0)::int AS n_ag
    FROM c GROUP BY c.iv
  ), lv2 AS (
    SELECT lvl.*, work / 1800 AS a_erl, work / offered AS aht,
           gen.erlang_c(work / 1800, n_ag) AS pw
    FROM lvl
  )
  SELECT c.*, l.n_ag, l.a_erl, l.aht, l.pw,
         CASE WHEN l.n_ag = 0 THEN 1800 + floor(random() * 1800)
              WHEN l.n_ag <= l.a_erl THEN 40 + floor(-ln(1 - random()) * 420)
              WHEN random() < l.pw THEN 2 + least(3000, floor(-ln(1 - random()) * l.aht / (l.n_ag - l.a_erl)))
              ELSE 1 + floor(random() * 4) END::int AS wait0
  FROM c JOIN lv2 l USING (iv);

  ALTER TABLE gen.q ADD COLUMN result text, ADD COLUMN wait int, ADD COLUMN operator_id smallint, ADD COLUMN rn int;
  UPDATE gen.q SET result = CASE WHEN wait0 > patience THEN CASE WHEN patience < 5 THEN 'short_abandon' ELSE 'abandoned' END
                                 ELSE 'answered' END,
                   wait = least(wait0, patience);

  UPDATE gen.q q SET rn = x.rn
  FROM (SELECT ctid AS id, row_number() OVER (PARTITION BY iv ORDER BY ts + wait * interval '1 second') AS rn
        FROM gen.q WHERE result = 'answered') x
  WHERE q.ctid = x.id;

  UPDATE gen.q q SET operator_id = a.operator_id,
         talk = (q.talk * CASE WHEN q.ts::date - a.hire_date < 60 THEN 1.35 WHEN q.ts::date - a.hire_date < 180 THEN 1.12 ELSE 1 END)::int,
         hold = (q.hold * CASE WHEN q.ts::date - a.hire_date < 60 THEN 1.7 WHEN q.ts::date - a.hire_date < 180 THEN 1.25 ELSE 1 END)::int,
         acw  = (q.acw  * CASE WHEN q.ts::date - a.hire_date < 60 THEN 1.5 WHEN q.ts::date - a.hire_date < 180 THEN 1.15 ELSE 1 END)::int
  FROM gen.agr a
  WHERE q.result = 'answered' AND a.iv = q.iv AND a.rk = 1 + (q.rn - 1) % a.cnt;

  UPDATE gen.q SET result = 'abandoned', wait = patience WHERE result = 'answered' AND operator_id IS NULL;

  -- запись звонков месяца: входящие + исходящие
  INSERT INTO calls
  SELECT v_off + row_number() OVER (ORDER BY st, coalesce(cl, 0), coalesce(op, 0)), dir, cl, op, tp, camp, st, ans, en, w, tk, hd, ac, res, tr
  FROM (
    SELECT 'inbound' AS dir, q.client_id AS cl, q.operator_id AS op, q.topic_id AS tp, NULL::smallint AS camp, q.ts AS st,
           CASE WHEN q.result = 'answered' THEN q.ts + q.wait * interval '1 second' END AS ans,
           q.ts + (q.wait + CASE WHEN q.result = 'answered' THEN q.talk + q.hold + q.acw ELSE 0 END) * interval '1 second' AS en,
           q.wait AS w,
           CASE WHEN q.result = 'answered' THEN q.talk ELSE 0 END AS tk,
           CASE WHEN q.result = 'answered' THEN q.hold ELSE 0 END AS hd,
           CASE WHEN q.result = 'answered' THEN q.acw ELSE 0 END AS ac,
           q.result AS res,
           q.result = 'answered' AND random() < 0.04 + CASE WHEN q.topic_id = 11 THEN 0.1 ELSE 0 END
                                 + CASE WHEN q.talk > 600 THEN 0.05 ELSE 0 END AS tr
    FROM gen.q q
    UNION ALL
    SELECT 'inbound', b.client_id, NULL, b.topic_id, NULL, b.ts, NULL, b.ts + (40 + floor(random() * 80)) * interval '1 second',
           0, 0, 0, 0, 'ivr_resolved', false
    FROM gen.inb b WHERE b.ts >= p_month AND b.ts < v_next AND b.is_ivr
    UNION ALL
    SELECT 'outbound', o.client_id, o.operator_id, NULL, o.campaign_id, o.ts,
           CASE WHEN o.result IN ('rpc','wrong_person') THEN o.ts + o.ring * interval '1 second' END,
           o.ts + (o.ring + o.talk + o.hold + o.acw) * interval '1 second',
           o.ring, o.talk, o.hold, o.acw, o.result, false
    FROM gen.outb o WHERE o.ts >= p_month AND o.ts < v_next
  ) z;

  -- интервалы WFM с нагрузкой (для исходящих время дозвона учитывается как разговор)
  INSERT INTO operator_intervals
  SELECT i.operator_id, i.iv, i.logged,
         greatest(0, i.logged - i.brk - i.trn - coalesce(x.tk + x.hd + x.ac, 0)),
         coalesce(x.tk, 0), coalesce(x.hd, 0), coalesce(x.ac, 0), i.brk, i.trn
  FROM gen.ivl i
  LEFT JOIN (
    SELECT operator_id, date_bin('30 minutes', coalesce(answer_ts, call_start_ts), '2000-01-01') AS iv,
           sum(talk_sec + CASE WHEN direction = 'outbound' THEN wait_sec ELSE 0 END)::int AS tk,
           sum(hold_sec)::int AS hd, sum(acw_sec)::int AS ac
    FROM calls
    WHERE call_start_ts >= p_month AND call_start_ts < v_next AND operator_id IS NOT NULL
    GROUP BY 1, 2
  ) x ON x.operator_id = i.operator_id AND x.iv = i.iv
  WHERE i.iv >= p_month AND i.iv < v_next;
END $$;

-- ---------------------------------------------------------------------
CREATE FUNCTION gen.f_surveys() RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  CREATE TABLE gen.sv AS
  WITH x AS (
    SELECT c.call_id, c.client_id, c.topic_id, c.call_start_ts, c.end_ts, c.wait_sec, c.call_result, c.operator_id,
           lead(c.call_start_ts) OVER (PARTITION BY c.client_id, c.topic_id ORDER BY c.call_start_ts) AS next_ts
    FROM calls c WHERE c.direction = 'inbound' AND c.client_id IS NOT NULL
  )
  SELECT x.call_id, x.client_id, x.end_ts,
         least(5, greatest(1, round(
             4.6 - CASE WHEN x.wait_sec > 180 THEN 0.95 WHEN x.wait_sec > 60 THEN 0.35 ELSE 0 END
                  - CASE WHEN x.next_ts < x.call_start_ts + interval '7 days' THEN 1.1 ELSE 0 END
                  - CASE WHEN x.call_start_ts::date - o.hire_date < 60 THEN 0.35 ELSE 0 END
                  - CASE WHEN x.topic_id IN (10, 11) THEN 0.5 ELSE 0 END
                  - CASE WHEN x.topic_id = 2 AND x.call_start_ts BETWEEN '2026-03-10' AND '2026-03-24' THEN 0.6 ELSE 0 END
                  - CASE WHEN x.topic_id = 4 AND x.call_start_ts BETWEEN '2026-04-01' AND '2026-06-30' THEN 0.5 ELSE 0 END
                  - CASE WHEN c.svc_problem THEN 0.6 ELSE 0 END
                  + 0.85 * gen.rnorm())))::int AS score,
         random() AS u_send, random() AS u_resp
  FROM x JOIN operators o USING (operator_id) JOIN gen.cl c USING (client_id)
  WHERE x.call_result = 'answered';

  INSERT INTO surveys
  SELECT row_number() OVER (ORDER BY sent, client_id), typ, client_id, call_id, sent,
         CASE WHEN resp THEN sent + (1 + floor(random() * 180)) * interval '1 minute' END,
         CASE WHEN resp THEN score END
  FROM (
    SELECT 'CSAT' AS typ, client_id, call_id, end_ts + (2 + floor(random() * 28)) * interval '1 minute' AS sent, score,
           u_resp < (ARRAY[0.38, 0.30, 0.14, 0.16, 0.26])[score] AS resp
    FROM gen.sv WHERE u_send < 0.45
    UNION ALL
    SELECT 'NPS', c.client_id, NULL::bigint,
           q.dt + (10 + floor(random() * 9)) * interval '1 hour' + floor(random() * 3600) * interval '1 second',
           least(10, greatest(0, round(8.6 + CASE WHEN c.seg = 'premium' THEN 0.6 ELSE 0 END
                                     + CASE WHEN c.salary THEN 0.5 ELSE 0 END
                                     - CASE WHEN c.svc_problem THEN 2.4 ELSE 0 END
                                     - CASE WHEN c.low_spender AND q.dt >= '2026-04-01' THEN 1.6 ELSE 0 END
                                     - CASE WHEN c.channel_id = 6 THEN 0.8 ELSE 0 END
                                     - CASE WHEN c.churn_month BETWEEN q.dt AND q.dt + interval '3 months' THEN 2.2 ELSE 0 END
                                     + 1.8 * gen.rnorm())))::int,
           random() < 0.28
    FROM gen.cl c
    CROSS JOIN (VALUES ('2025-03-15'::date), ('2025-06-16'), ('2025-09-15'), ('2025-12-15'),
                       ('2026-03-16'), ('2026-06-15'), ('2026-09-15')) q(dt)
    WHERE c.activation_date <= q.dt - 60 AND (c.churn_month IS NULL OR c.churn_month > q.dt)
      AND random() < 0.08
  ) z;
END $$;

-- ---------------------------------------------------------------------
CREATE FUNCTION gen.f_complaints() RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  INSERT INTO complaints
  SELECT row_number() OVER (ORDER BY created), client_id, call_id, created, cat,
         CASE WHEN created > '2026-11-20' OR u < 0.03 THEN 'in_progress' ELSE 'resolved' END,
         CASE WHEN created > '2026-11-20' OR u < 0.03 THEN NULL
              ELSE created + least(40, 0.2 + exp(1.1 + 0.8 * gen.rnorm())) * interval '1 day' END,
         CASE WHEN cat = 'Мошенничество' AND random() < 0.2 THEN round((100000 + random() * 1900000)::numeric, -3)
              WHEN random() < 0.05 THEN 50000 ELSE 0 END
  FROM (
    SELECT c.client_id, c.call_id, c.end_ts + floor(random() * 1800) * interval '1 second' AS created,
           CASE c.topic_id WHEN 10 THEN (ARRAY['Качество обслуживания','Сроки решения вопроса','Некорректная консультация'])[gen.pick(ARRAY[50,30,20])]
                           WHEN 11 THEN 'Мошенничество' WHEN 4 THEN 'Комиссии и тарифы'
                           WHEN 2 THEN 'Работа приложения' ELSE 'Долгое ожидание на линии' END AS cat,
           random() AS u
    FROM calls c
    WHERE c.direction = 'inbound' AND c.client_id IS NOT NULL AND (
          (c.topic_id = 10 AND c.call_result = 'answered')
       OR (c.topic_id = 11 AND c.call_result = 'answered' AND random() < 0.35)
       OR (c.topic_id = 4 AND c.call_result = 'answered' AND c.call_start_ts BETWEEN '2026-04-01' AND '2026-06-30' AND random() < 0.08)
       OR (c.topic_id = 2 AND c.call_result = 'answered' AND c.call_start_ts BETWEEN '2026-03-10' AND '2026-03-24' AND random() < 0.06)
       OR (c.call_result = 'abandoned' AND c.wait_sec > 240 AND random() < 0.03))
  ) z;
END $$;

-- ---------------------------------------------------------------------
CREATE FUNCTION gen.f_marketing() RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  INSERT INTO marketing_spend
  SELECT date_trunc('month', c.reg_date)::date, c.channel_id,
         round((count(*) * (ARRAY[90000, 20000, 70000, 50000, 80000, 180000, 110000])[c.channel_id]
                * (0.85 + random() * 0.3))::numeric, -3)
  FROM gen.cl c GROUP BY 1, 2;
END $$;

-- ===================== ЗАПУСК ГЕНЕРАЦИИ =====================
SELECT setseed(0.42);
SELECT gen.f_reference();
SELECT gen.f_clients(50000);
SELECT gen.f_churn();
SELECT gen.f_clients_insert();
SELECT gen.f_accounts();
INSERT INTO experiment_assignments
  SELECT 1, client_id, onb_variant, reg_date + time '00:00' + floor(random()*86400) * interval '1 second' FROM gen.cl WHERE onb_variant IS NOT NULL
  UNION ALL
  SELECT 2, client_id, ret_variant, '2026-08-01 10:00' FROM gen.cl WHERE ret_variant IS NOT NULL;
SELECT gen.f_txn(m::date) FROM generate_series('2024-07-01'::date, '2026-11-01', interval '1 month') m;
SELECT gen.f_app(m::date) FROM generate_series('2026-01-01'::date, '2026-11-01', interval '1 month') m;
SELECT gen.f_apps_organic();
DROP TABLE gen.cm;
SELECT gen.f_staff();
SELECT gen.f_intervals(m::date) FROM generate_series('2025-01-01'::date, '2026-11-01', interval '1 month') m;
SELECT gen.f_campaigns();
SELECT gen.f_outbound(m::date) FROM generate_series('2025-01-01'::date, '2026-11-01', interval '1 month') m;
SELECT gen.f_loans();
SELECT gen.f_sales_accounts();
DROP TABLE gen.app_dec, gen.ln, gen.lp, gen.ls, gen.dep, gen.apps, gen.sales, gen.att, gen.ld;
SELECT gen.f_arrivals_setup();
SELECT gen.f_arrivals(m::date) FROM generate_series('2025-01-01'::date, '2026-11-01', interval '1 month') m;
SELECT gen.f_arrivals_finish();
SELECT gen.f_queue(m::date) FROM generate_series('2025-01-01'::date, '2026-11-01', interval '1 month') m;
DROP TABLE gen.inb, gen.q, gen.ivl, gen.outb, gen.ag, gen.agr, gen.iss, gen.iss2, gen.iss3, gen.tw;
SELECT gen.f_surveys();
SELECT gen.f_complaints();
SELECT gen.f_marketing();

-- =====================================================================
--  Часть 5. Внешние ключи, индексы, описания таблиц, очистка
-- =====================================================================
INSERT INTO transactions
SELECT (SELECT max(txn_id) FROM transactions) + row_number() OVER (), 900000 + (g % 12) + 1,
       '2024-07-01 03:00'::timestamp + g * interval '7 hours', 'purchase', 1, 'Онлайн-покупки', 'ecom', 'completed'
FROM generate_series(1, 36) g;

DROP SCHEMA gen CASCADE;

ALTER TABLE transactions        ADD FOREIGN KEY (account_id)  REFERENCES accounts;
ALTER TABLE app_activity_daily  ADD FOREIGN KEY (client_id)   REFERENCES clients;
ALTER TABLE loan_payments       ADD FOREIGN KEY (loan_id)     REFERENCES loans;
ALTER TABLE calls               ADD FOREIGN KEY (client_id)   REFERENCES clients;
ALTER TABLE calls               ADD FOREIGN KEY (operator_id) REFERENCES operators;
ALTER TABLE calls               ADD FOREIGN KEY (topic_id)    REFERENCES call_topics;
ALTER TABLE calls               ADD FOREIGN KEY (campaign_id) REFERENCES campaigns;
ALTER TABLE operator_intervals  ADD FOREIGN KEY (operator_id) REFERENCES operators;
ALTER TABLE surveys             ADD FOREIGN KEY (client_id)   REFERENCES clients;
ALTER TABLE surveys             ADD FOREIGN KEY (call_id)     REFERENCES calls;

CREATE INDEX ix_clients_reg        ON clients (registration_date);
CREATE INDEX ix_accounts_client    ON accounts (client_id);
CREATE INDEX ix_txn_account_ts     ON transactions (account_id, txn_ts);
CREATE INDEX ix_app_date           ON app_activity_daily (activity_date);
CREATE INDEX ix_loans_client       ON loans (client_id);
CREATE INDEX ix_lp_loan            ON loan_payments (loan_id);
CREATE INDEX ix_la_client          ON loan_applications (client_id);
CREATE INDEX ix_calls_start        ON calls (call_start_ts);
CREATE INDEX ix_calls_client       ON calls (client_id, call_start_ts);
CREATE INDEX ix_calls_operator     ON calls (operator_id, call_start_ts);
CREATE INDEX ix_shifts_op_date     ON operator_shifts (operator_id, shift_date);
CREATE INDEX ix_oi_interval        ON operator_intervals (interval_start);
CREATE INDEX ix_leads_campaign     ON campaign_leads (campaign_id, loaded_date);
CREATE INDEX ix_leads_client       ON campaign_leads (client_id);
CREATE INDEX ix_surveys_client     ON surveys (client_id);
CREATE INDEX ix_surveys_call       ON surveys (call_id);
CREATE INDEX ix_complaints_client  ON complaints (client_id);
CREATE INDEX ix_exp_client         ON experiment_assignments (client_id);

COMMENT ON TABLE calendar IS 'Календарь 2024–2026: дни недели, выходные и праздники Узбекистана';
COMMENT ON TABLE branches IS 'Отделения банка';
COMMENT ON TABLE acquisition_channels IS 'Каналы привлечения клиентов';
COMMENT ON TABLE marketing_spend IS 'Расходы на привлечение по каналам и месяцам (для CAC и ROI)';
COMMENT ON TABLE products IS 'Продукты банка';
COMMENT ON TABLE product_tariffs IS 'История тарифов (SCD тип 2: valid_from, valid_to)';
COMMENT ON TABLE clients IS 'Клиенты. status = closed только при официальном закрытии; ушедшие без закрытия остаются active';
COMMENT ON TABLE accounts IS 'Счета клиентов: карты, кредиты, депозиты, страховки';
COMMENT ON TABLE transactions IS 'Операции по счетам. Для аналитики берите status = completed';
COMMENT ON TABLE loan_applications IS 'Заявки на кредиты и кредитные карты с решением скоринга';
COMMENT ON TABLE loans IS 'Выданные кредиты';
COMMENT ON TABLE loan_payments IS 'График и факт платежей по кредитам, dpd = дни просрочки';
COMMENT ON TABLE app_releases IS 'Релизы мобильного приложения';
COMMENT ON TABLE app_activity_daily IS 'Дни, когда клиент заходил в приложение (логи хранятся с 01.01.2026)';
COMMENT ON TABLE operators IS 'Операторы и супервайзеры контакт-центра';
COMMENT ON TABLE call_topics IS 'Тематики обращений';
COMMENT ON TABLE operator_shifts IS 'Плановые смены и фактический вход и выход из системы';
COMMENT ON TABLE calls IS 'Входящие и исходящие звонки (с 01.01.2025). wait_sec у исходящих = время дозвона';
COMMENT ON TABLE operator_intervals IS '30-минутные интервалы работы оператора (выгрузка WFM)';
COMMENT ON TABLE campaigns IS 'Кампании телесейлса';
COMMENT ON TABLE campaign_leads IS 'Лиды кампаний и итог обработки';
COMMENT ON TABLE surveys IS 'Опросы CSAT (1–5, после звонка) и NPS (0–10, раз в квартал)';
COMMENT ON TABLE complaints IS 'Жалобы клиентов';
COMMENT ON TABLE experiments IS 'A/B-тесты';
COMMENT ON TABLE experiment_assignments IS 'Распределение клиентов по группам A/B-тестов';

ANALYZE;

-- =====================================================================
-- 6. Согласование нагрузки операторов с очередью звонков
-- Исправление нагрузки операторов (operator_intervals) — согласование с очередью звонков.
-- 1) Время каждого звонка распределяется по 30-минутным интервалам, которые звонок реально занимал;
--    если звонков больше, чем доступного времени, интервал загружен на 100% (не больше 30 минут работы).
-- 2) В перегруженных интервалах (низкий SL) часть брошенных звонков с ожиданием > 20 сек становится
--    отвеченными: операторы были заняты, клиенты ждали дольше 20 сек. SL и число звонков не меняются.
-- 3) Повторный пересчёт интервалов с учётом новых отвеченных звонков.
DROP SCHEMA IF EXISTS fx CASCADE;
CREATE SCHEMA fx;

-- 1) пересчёт

DROP TABLE IF EXISTS fx.load;
CREATE TABLE fx.load AS
SELECT x.operator_id, g.iv,
       sum(x.tk * o.ov / x.dur) AS tk, sum(x.hd * o.ov / x.dur) AS hd, sum(x.ac * o.ov / x.dur) AS ac
FROM (
  SELECT operator_id,
         CASE WHEN direction = 'outbound' THEN call_start_ts ELSE answer_ts END AS s, end_ts AS e,
         talk_sec + CASE WHEN direction = 'outbound' THEN wait_sec ELSE 0 END AS tk, hold_sec AS hd, acw_sec AS ac,
         greatest(1, extract(epoch FROM end_ts - CASE WHEN direction = 'outbound' THEN call_start_ts ELSE answer_ts END)) AS dur
  FROM calls
  WHERE operator_id IS NOT NULL AND (direction = 'outbound' OR call_result = 'answered')
) x
CROSS JOIN LATERAL generate_series(date_bin('30 minutes', x.s, '2000-01-01'), x.e - interval '1 second', interval '30 minutes') g(iv)
CROSS JOIN LATERAL (SELECT extract(epoch FROM least(x.e, g.iv + interval '30 minutes') - greatest(x.s, g.iv)) AS ov) o
WHERE x.e > x.s
GROUP BY 1, 2;

UPDATE operator_intervals i
SET talk_sec = n.tk, hold_sec = n.hd, acw_sec = greatest(0, least(n.ac, n.avail - n.tk - n.hd)), ready_sec = greatest(0, n.avail - n.tk - n.hd - n.ac)
FROM (
  SELECT q.operator_id, q.interval_start, q.avail,
         round(q.tk * q.k)::int AS tk, round(q.hd * q.k)::int AS hd, round(q.ac * q.k)::int AS ac
  FROM (
    SELECT i2.operator_id, i2.interval_start,
           greatest(0, i2.logged_in_sec - i2.aux_break_sec - i2.aux_training_sec) AS avail,
           coalesce(l.tk, 0) AS tk, coalesce(l.hd, 0) AS hd, coalesce(l.ac, 0) AS ac,
           CASE WHEN coalesce(l.tk + l.hd + l.ac, 0) = 0 THEN 0
                ELSE least(1.0, greatest(0, i2.logged_in_sec - i2.aux_break_sec - i2.aux_training_sec) / (l.tk + l.hd + l.ac)) END AS k
    FROM operator_intervals i2
    LEFT JOIN fx.load l ON l.operator_id = i2.operator_id AND l.iv = i2.interval_start
  ) q
) n
WHERE i.operator_id = n.operator_id AND i.interval_start = n.interval_start;

-- 2) перегруженные интервалы
CREATE TABLE fx.tp AS
SELECT topic_id, avg(talk_sec) AS t, avg(hold_sec) AS h, avg(acw_sec) AS a
FROM calls WHERE direction = 'inbound' AND call_result = 'answered' GROUP BY topic_id;

CREATE TABLE fx.iv AS
WITH ops AS (
  SELECT i.interval_start AS iv, sum(i.ready_sec) AS ready, sum(i.talk_sec + i.hold_sec + i.acw_sec) AS busy
  FROM operator_intervals i JOIN operators o USING (operator_id)
  WHERE o.team = 'Входящая линия' GROUP BY 1
), cl AS (
  SELECT date_bin('30 minutes', call_start_ts, '2000-01-01') AS iv,
         count(*) FILTER (WHERE call_result = 'answered' AND wait_sec <= 20)::float
           / nullif(count(*) FILTER (WHERE call_result IN ('answered','abandoned')), 0) AS sl
  FROM calls WHERE direction = 'inbound' GROUP BY 1
)
SELECT ops.iv, ops.ready, ops.busy, cl.sl,
       greatest(0, (CASE WHEN cl.sl < 0.5 THEN 0.94 WHEN cl.sl < 0.7 THEN 0.90 WHEN cl.sl < 0.8 THEN 0.85 ELSE 0 END)
                   * (ops.ready + ops.busy) - ops.busy) AS extra
FROM ops JOIN cl USING (iv);

CREATE TABLE fx.cand AS
SELECT c.call_id, x.iv, x.extra,
       greatest(30, round(tp.t * (0.4 + 1.2 * random())))::int AS talk,
       round(tp.h * 1.6 * random())::int AS hold,
       greatest(5, round(tp.a * (0.5 + random())))::int AS acw
FROM calls c
JOIN fx.iv x ON x.iv = date_bin('30 minutes', c.call_start_ts, '2000-01-01')
JOIN fx.tp tp USING (topic_id)
WHERE c.direction = 'inbound' AND c.call_result = 'abandoned' AND c.wait_sec > 20 AND x.extra > 0;

CREATE TABLE fx.sel AS
SELECT * FROM (
  SELECT f.*, sum(talk + hold + acw) OVER (PARTITION BY iv ORDER BY md5(call_id::text)) AS cum
  FROM fx.cand f
) z WHERE cum <= extra;

CREATE TABLE fx.opr AS
SELECT i.interval_start AS iv, i.operator_id,
       sum(i.ready_sec) OVER w - i.ready_sec AS lo, sum(i.ready_sec) OVER w AS hi
FROM operator_intervals i JOIN operators o USING (operator_id)
WHERE o.team = 'Входящая линия' AND i.ready_sec > 0
  AND i.interval_start IN (SELECT DISTINCT iv FROM fx.sel)
WINDOW w AS (PARTITION BY i.interval_start ORDER BY i.operator_id);

CREATE TABLE fx.asg AS
SELECT s.call_id, s.iv, s.talk, s.hold, s.acw, o.operator_id
FROM fx.sel s
JOIN fx.opr o ON o.iv = s.iv
 AND (s.cum - (s.talk + s.hold + s.acw) / 2.0) >= o.lo
 AND (s.cum - (s.talk + s.hold + s.acw) / 2.0) <  o.hi;

UPDATE calls c
SET call_result = 'answered', operator_id = a.operator_id,
    answer_ts = c.call_start_ts + c.wait_sec * interval '1 second',
    talk_sec = a.talk, hold_sec = a.hold, acw_sec = a.acw,
    end_ts = c.call_start_ts + (c.wait_sec + a.talk + a.hold + a.acw) * interval '1 second',
    is_transferred = false
FROM fx.asg a WHERE c.call_id = a.call_id;


-- 3) пересчёт

DROP TABLE IF EXISTS fx.load;
CREATE TABLE fx.load AS
SELECT x.operator_id, g.iv,
       sum(x.tk * o.ov / x.dur) AS tk, sum(x.hd * o.ov / x.dur) AS hd, sum(x.ac * o.ov / x.dur) AS ac
FROM (
  SELECT operator_id,
         CASE WHEN direction = 'outbound' THEN call_start_ts ELSE answer_ts END AS s, end_ts AS e,
         talk_sec + CASE WHEN direction = 'outbound' THEN wait_sec ELSE 0 END AS tk, hold_sec AS hd, acw_sec AS ac,
         greatest(1, extract(epoch FROM end_ts - CASE WHEN direction = 'outbound' THEN call_start_ts ELSE answer_ts END)) AS dur
  FROM calls
  WHERE operator_id IS NOT NULL AND (direction = 'outbound' OR call_result = 'answered')
) x
CROSS JOIN LATERAL generate_series(date_bin('30 minutes', x.s, '2000-01-01'), x.e - interval '1 second', interval '30 minutes') g(iv)
CROSS JOIN LATERAL (SELECT extract(epoch FROM least(x.e, g.iv + interval '30 minutes') - greatest(x.s, g.iv)) AS ov) o
WHERE x.e > x.s
GROUP BY 1, 2;

UPDATE operator_intervals i
SET talk_sec = n.tk, hold_sec = n.hd, acw_sec = greatest(0, least(n.ac, n.avail - n.tk - n.hd)), ready_sec = greatest(0, n.avail - n.tk - n.hd - n.ac)
FROM (
  SELECT q.operator_id, q.interval_start, q.avail,
         round(q.tk * q.k)::int AS tk, round(q.hd * q.k)::int AS hd, round(q.ac * q.k)::int AS ac
  FROM (
    SELECT i2.operator_id, i2.interval_start,
           greatest(0, i2.logged_in_sec - i2.aux_break_sec - i2.aux_training_sec) AS avail,
           coalesce(l.tk, 0) AS tk, coalesce(l.hd, 0) AS hd, coalesce(l.ac, 0) AS ac,
           CASE WHEN coalesce(l.tk + l.hd + l.ac, 0) = 0 THEN 0
                ELSE least(1.0, greatest(0, i2.logged_in_sec - i2.aux_break_sec - i2.aux_training_sec) / (l.tk + l.hd + l.ac)) END AS k
    FROM operator_intervals i2
    LEFT JOIN fx.load l ON l.operator_id = i2.operator_id AND l.iv = i2.interval_start
  ) q
) n
WHERE i.operator_id = n.operator_id AND i.interval_start = n.interval_start;

DROP SCHEMA fx CASCADE;
ANALYZE calls;
ANALYZE operator_intervals;
