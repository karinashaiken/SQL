CREATE DATABASE	customers_transactions;
update customers set gender = null where gender = '';
update customers set age = null where age = '';
alter table customers modify age int null;

select * from customers;
show columns from customers;
CREATE TABLE Transactions
(date_new DATE,
Id_check INT,
ID_client INT,
Count_products DECIMAL(10,3),
Sum_payment DECIMAL(10,2));

LOAD DATA INFILE "C:\\ProgramData\\MySQL\\MySQL Server 8.0\\Uploads\\transactions_info.xlsx - TRANSACTIONS.csv"
INTO TABLE transactions
FIELDS TERMINATED BY ','
LINES TERMINATED BY '\n'
IGNORE 1 ROWS;

SHOW VARIABLES LIKE 'secure_file_priv';
select * from transactions;

-- Используя данные таблиц customer_info.xlsx (информация о клиентах) и transactions._info.xlsx 
-- (информация о транзакциях за период с 01.06.2015 по 01.06.2016), нужно вывести:
-- 1.список клиентов с непрерывной историей за год, то есть каждый месяц на регулярной основе без пропусков 
-- за указанный годовой период, средний чек за период с 01.06.2015 по 01.06.2016, средняя сумма покупок за месяц, 
-- количество всех операций по клиенту за период;

-- 1.1.Список месяцев за период
CREATE TEMPORARY TABLE months_covered AS
SELECT DATE_FORMAT(DATE_ADD('2015-06-01', INTERVAL a + (10 * b) MONTH), '%Y-%m') AS month_year
FROM (SELECT 0 a UNION SELECT 1 UNION SELECT 2 UNION SELECT 3 UNION SELECT 4 
      UNION SELECT 5 UNION SELECT 6 UNION SELECT 7 UNION SELECT 8 UNION SELECT 9) a,
     (SELECT 0 b UNION SELECT 1) b
WHERE DATE_ADD('2015-06-01', INTERVAL a + (10 * b) MONTH) < '2016-06-01';

-- 1.2.Выделим клиентов с непрерывными покупками по месяцам
CREATE TEMPORARY TABLE active_clients AS
SELECT ID_client
FROM (
    SELECT t.ID_client, DATE_FORMAT(t.date_new, '%Y-%m') AS month_year
    FROM transactions t
    WHERE t.date_new BETWEEN '2015-06-01' AND '2016-06-01'
    GROUP BY t.ID_client, DATE_FORMAT(t.date_new, '%Y-%m')
) AS sub
GROUP BY ID_client
HAVING COUNT(DISTINCT month_year) = (SELECT COUNT(*) FROM months_covered);

-- 1.3.Средний чек за весь период
CREATE TEMPORARY TABLE avg_check AS
SELECT ID_client, AVG(Sum_payment) AS avg_check
FROM transactions
WHERE date_new BETWEEN '2015-06-01' AND '2016-06-01'
GROUP BY ID_client;

-- 1.4.Средняя сумма покупок в месяц
CREATE TEMPORARY TABLE avg_monthly_sum AS
SELECT ID_clent, SUM(Sum_payment)/12 AS avg_monthly_sum
FROM transactions
WHERE date_new BETWEEN '2015-06-01' AND '2016-06-01'
GROUP BY ID_client;

-- 1.5.Количество операций
CREATE TEMPORARY TABLE operation_count AS
SELECT ID_client, COUNT(*) AS operations
FROM transactions
WHERE date_new BETWEEN '2015-06-01' AND '2016-06-01'
GROUP BY ID_client;

-- 1.6.Вывод всех метрик
SELECT 
  c.Id_client,
  ac.avg_check,
  ams.avg_monthly_sum,
  oc.operations
FROM active_clients a
JOIN avg_check ac ON a.ID_client = ac.ID_client
JOIN avg_monthly_sum ams ON a.ID_client = ams.ID_client
JOIN operation_count oc ON a.ID_client = oc.ID_client
JOIN customers c ON a.ID_client = c.Id_client;

-- 2.информацию в разрезе месяцев:
-- a)средняя сумма чека в месяц;
-- b)среднее количество операций в месяц;
-- c)среднее количество клиентов, которые совершали операции;
-- d)долю от общего количества операций за год и долю в месяц от общей суммы операций;
-- e)вывести % соотношение M/F/NA в каждом месяце с их долей затрат;

-- 2.A) Средняя сумма чека в месяц
SELECT 
    DATE_FORMAT(date_new, '%Y-%m') AS month,
    ROUND(AVG(Sum_payment), 2) AS avg_check_per_month
FROM transactions
WHERE date_new BETWEEN '2015-06-01' AND '2016-06-01'
GROUP BY month
ORDER BY month;

-- 2.B) Среднее количество операций в месяц
SELECT 
    ROUND(COUNT(*) / 12, 2) AS avg_transactions_per_month
FROM transactions
WHERE date_new BETWEEN '2015-06-01' AND '2016-06-01';

-- 2.C) Среднее количество клиентов, которые совершали операции (по месяцам)
SELECT 
    ROUND(AVG(monthly_client_count), 2) AS avg_clients_per_month
FROM (
    SELECT 
        DATE_FORMAT(date_new, '%Y-%m') AS month,
        COUNT(DISTINCT ID_client) AS monthly_client_count
    FROM transactions
    WHERE date_new BETWEEN '2015-06-01' AND '2016-06-01'
    GROUP BY month
) AS monthly_counts;

-- 2.D) Доля от общего количества операций и доля от суммы за период
SELECT 
    monthly_stats.month,
    monthly_stats.ops_in_month,
    ROUND(monthly_stats.ops_in_month / totals.total_ops * 100, 2) AS ops_percent,
    monthly_stats.sum_in_month,
    ROUND(monthly_stats.sum_in_month / totals.total_sum * 100, 2) AS sum_percent
FROM (
    SELECT 
        DATE_FORMAT(date_new, '%Y-%m') AS month,
        COUNT(*) AS ops_in_month,
        SUM(Sum_payment) AS sum_in_month
    FROM transactions
    WHERE date_new BETWEEN '2015-06-01' AND '2016-06-01'
    GROUP BY DATE_FORMAT(date_new, '%Y-%m')
) AS monthly_stats
CROSS JOIN (
    SELECT 
        COUNT(*) AS total_ops,
        SUM(Sum_payment) AS total_sum
    FROM transactions
    WHERE date_new BETWEEN '2015-06-01' AND '2016-06-01'
) AS totals
ORDER BY monthly_stats.month;

-- 2.E) % соотношение M/F/NA и их доля затрат по месяцам
SELECT
    gender_stats.month,
    gender_stats.Gender,
    gender_stats.transactions_count,
    ROUND(gender_stats.transactions_count / monthly.total_trans * 100, 2) AS trans_percent,
    ROUND(gender_stats.total_spending, 2) AS total_spending,
    ROUND(gender_stats.total_spending / monthly.total_sum * 100, 2) AS spend_percent
FROM (
    SELECT
        DATE_FORMAT(t.date_new, '%Y-%m') AS month,
        c.Gender,
        COUNT(*) AS transactions_count,
        SUM(t.Sum_payment) AS total_spending
    FROM transactions t
    JOIN customers c ON t.ID_client = c.Id_client
    WHERE t.date_new BETWEEN '2015-06-01' AND '2016-06-01'
    GROUP BY DATE_FORMAT(t.date_new, '%Y-%m'), c.Gender
) AS gender_stats
JOIN (
    SELECT
        DATE_FORMAT(date_new, '%Y-%m') AS month,
        COUNT(*) AS total_trans,
        SUM(Sum_payment) AS total_sum
    FROM transactions
    WHERE date_new BETWEEN '2015-06-01' AND '2016-06-01'
    GROUP BY DATE_FORMAT(date_new, '%Y-%m')
) AS monthly ON gender_stats.month = monthly.month
ORDER BY gender_stats.month, gender_stats.Gender;

-- 3.возрастные группы клиентов с шагом 10 лет и отдельно клиентов, у которых нет данной информации,
-- с параметрами сумма и количество операций за весь период, и поквартально - средние показатели и %.

-- 3.1. Создание возрастных групп с NA
SELECT
    CASE
        WHEN c.Age IS NULL THEN 'NA'
        WHEN c.Age < 10 THEN '0-9'
        WHEN c.Age BETWEEN 10 AND 19 THEN '10-19'
        WHEN c.Age BETWEEN 20 AND 29 THEN '20-29'
        WHEN c.Age BETWEEN 30 AND 39 THEN '30-39'
        WHEN c.Age BETWEEN 40 AND 49 THEN '40-49'
        WHEN c.Age BETWEEN 50 AND 59 THEN '50-59'
        WHEN c.Age BETWEEN 60 AND 69 THEN '60-69'
        WHEN c.Age >= 70 THEN '70+'
    END AS age_group,
    COUNT(*) AS total_transactions,
    SUM(t.Sum_payment) AS total_sum
FROM transactions t
JOIN customers c ON t.ID_client = c.Id_client
WHERE t.date_new BETWEEN '2015-06-01' AND '2016-06-01'
GROUP BY age_group
ORDER BY age_group;

-- 3.2. Поквартальный анализ: средние показатели и доли (%)
SELECT
    age_stats.quarter,
    age_stats.age_group,
    age_stats.avg_transactions,
    age_stats.avg_sum,
    ROUND(age_stats.avg_transactions / total_q.total_trans * 100, 2) AS trans_percent,
    ROUND(age_stats.avg_sum / total_q.total_sum * 100, 2) AS sum_percent
FROM (
    SELECT
        CONCAT(YEAR(t.date_new), '-Q', QUARTER(t.date_new)) AS quarter,
        CASE
            WHEN c.Age IS NULL THEN 'NA'
            WHEN c.Age < 10 THEN '0-9'
            WHEN c.Age BETWEEN 10 AND 19 THEN '10-19'
            WHEN c.Age BETWEEN 20 AND 29 THEN '20-29'
            WHEN c.Age BETWEEN 30 AND 39 THEN '30-39'
            WHEN c.Age BETWEEN 40 AND 49 THEN '40-49'
            WHEN c.Age BETWEEN 50 AND 59 THEN '50-59'
            WHEN c.Age BETWEEN 60 AND 69 THEN '60-69'
            WHEN c.Age >= 70 THEN '70+'
        END AS age_group,
        COUNT(*) AS avg_transactions,
        SUM(t.Sum_payment) AS avg_sum
    FROM transactions t
    JOIN customers c ON t.ID_client = c.Id_client
    WHERE t.date_new BETWEEN '2015-06-01' AND '2016-06-01'
    GROUP BY quarter, age_group
) AS age_stats
JOIN (
    SELECT
        CONCAT(YEAR(date_new), '-Q', QUARTER(date_new)) AS quarter,
        COUNT(*) AS total_trans,
        SUM(Sum_payment) AS total_sum
    FROM transactions
    WHERE date_new BETWEEN '2015-06-01' AND '2016-06-01'
    GROUP BY quarter
) AS total_q ON age_stats.quarter = total_q.quarter
ORDER BY age_stats.quarter, age_stats.age_group;






