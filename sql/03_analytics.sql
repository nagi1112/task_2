SET search_path TO tender_platform, public;

-- Запрос 1. Топ-3 исполнителя по сумме и количеству выигранных лотов
-- за последние 30 календарных дней.
SELECT
    c.id AS company_id,
    c.legal_name,
    count(DISTINCT ctr.lot_id) AS won_lots,
    count(DISTINCT l.tender_id) AS won_tenders,
    sum(ctr.contract_amount) AS total_contract_amount,
    round(avg(ctr.contract_amount), 2) AS average_contract_amount
FROM contractors ctr
JOIN companies c ON c.id = ctr.contractor_company_id
JOIN lots l ON l.id = ctr.lot_id
WHERE ctr.awarded_at >= now() - interval '30 days'
GROUP BY c.id, c.legal_name
ORDER BY total_contract_amount DESC, won_lots DESC, c.id
LIMIT 3;

-- Запрос 2. Конкуренция и экономия заказчиков за последние 90 дней.
-- Сначала агрегируем ставки по лоту, чтобы избежать размножения сумм при JOIN.
WITH bid_stats AS (
    SELECT
        b.lot_id,
        count(*) FILTER (WHERE b.status <> 'withdrawn') AS valid_bid_count,
        min(b.amount) FILTER (WHERE b.status <> 'withdrawn') AS minimum_bid
    FROM bids b
    GROUP BY b.lot_id
),
lot_results AS (
    SELECT
        t.customer_company_id,
        t.id AS tender_id,
        l.id AS lot_id,
        l.budget,
        ctr.contract_amount,
        coalesce(bs.valid_bid_count, 0) AS valid_bid_count,
        bs.minimum_bid
    FROM tenders t
    JOIN lots l ON l.tender_id = t.id
    LEFT JOIN contractors ctr ON ctr.lot_id = l.id
    LEFT JOIN bid_stats bs ON bs.lot_id = l.id
    WHERE t.published_at >= now() - interval '90 days'
)
SELECT
    c.id AS customer_id,
    c.legal_name AS customer_name,
    count(DISTINCT lr.tender_id) AS tender_count,
    count(*) AS lot_count,
    round(avg(lr.valid_bid_count), 2) AS average_bids_per_lot,
    sum(lr.budget) AS total_initial_budget,
    sum(lr.contract_amount) AS total_awarded_amount,
    sum(lr.budget - lr.contract_amount)
        FILTER (WHERE lr.contract_amount IS NOT NULL) AS absolute_savings,
    round(
        100 * sum(lr.budget - lr.contract_amount)
            FILTER (WHERE lr.contract_amount IS NOT NULL)
        / NULLIF(sum(lr.budget)
            FILTER (WHERE lr.contract_amount IS NOT NULL), 0),
        2
    ) AS savings_percent
FROM lot_results lr
JOIN companies c ON c.id = lr.customer_company_id
GROUP BY c.id, c.legal_name
ORDER BY savings_percent DESC NULLS LAST, total_initial_budget DESC;

