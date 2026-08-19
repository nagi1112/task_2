BEGIN;
SET search_path TO tender_platform, public;

INSERT INTO companies (legal_name, tax_id, registration_number, email) VALUES
    ('АО Городская инфраструктура', '6671000001', '1026600000001', 'tender@city.example'),
    ('ООО УралСтрой',              '6671000002', '1026600000002', 'bid@uralstroy.example'),
    ('ООО ТехСервис',              '6671000003', '1026600000003', 'sales@techservice.example'),
    ('ООО Вектор Поставка',        '6671000004', '1026600000004', 'office@vector.example')
ON CONFLICT (tax_id) DO NOTHING;

INSERT INTO tenders (
    procurement_number, customer_company_id, title, description,
    status, published_at, submission_deadline, closed_at
)
SELECT '2026-001', c.id, 'Поставка серверного оборудования',
       'Два независимых лота на серверы и сетевое оборудование',
       'closed', now() - interval '20 days', now() - interval '12 days', now() - interval '10 days'
FROM companies c WHERE c.tax_id = '6671000001'
ON CONFLICT (procurement_number) DO NOTHING;

INSERT INTO tenders (
    procurement_number, customer_company_id, title, description,
    status, published_at, submission_deadline, closed_at
)
SELECT '2026-002', c.id, 'Ремонт административного здания',
       'Капитальный ремонт помещений и инженерных сетей',
       'closed', now() - interval '15 days', now() - interval '8 days', now() - interval '6 days'
FROM companies c WHERE c.tax_id = '6671000001'
ON CONFLICT (procurement_number) DO NOTHING;

INSERT INTO lots (tender_id, lot_number, title, budget, currency, quantity, unit)
SELECT t.id, v.lot_number, v.title, v.budget, 'RUB', 1, 'комплект'
FROM tenders t
CROSS JOIN (VALUES
    (1, 'Серверное оборудование', 8000000.00::numeric),
    (2, 'Сетевое оборудование',   3500000.00::numeric)
) AS v(lot_number, title, budget)
WHERE t.procurement_number = '2026-001'
ON CONFLICT (tender_id, lot_number) DO NOTHING;

INSERT INTO lots (tender_id, lot_number, title, budget, currency, quantity, unit)
SELECT t.id, 1, 'Капитальный ремонт здания', 12000000.00, 'RUB', 1, 'работа'
FROM tenders t
WHERE t.procurement_number = '2026-002'
ON CONFLICT (tender_id, lot_number) DO NOTHING;

INSERT INTO bids (lot_id, bidder_company_id, amount, status, submitted_at)
SELECT l.id, c.id, v.amount, v.status::bid_status, now() - v.age
FROM lots l
JOIN tenders t ON t.id = l.tender_id
CROSS JOIN (VALUES
    ('6671000002', 7600000.00::numeric, 'lost', interval '14 days'),
    ('6671000003', 7350000.00::numeric, 'won',  interval '13 days'),
    ('6671000004', 7700000.00::numeric, 'lost', interval '13 days')
) AS v(tax_id, amount, status, age)
JOIN companies c ON c.tax_id = v.tax_id
WHERE t.procurement_number = '2026-001' AND l.lot_number = 1
ON CONFLICT (lot_id, bidder_company_id) DO NOTHING;

INSERT INTO bids (lot_id, bidder_company_id, amount, status, submitted_at)
SELECT l.id, c.id, v.amount, v.status::bid_status, now() - v.age
FROM lots l
JOIN tenders t ON t.id = l.tender_id
CROSS JOIN (VALUES
    ('6671000003', 3300000.00::numeric, 'lost', interval '13 days'),
    ('6671000004', 3150000.00::numeric, 'won',  interval '12 days')
) AS v(tax_id, amount, status, age)
JOIN companies c ON c.tax_id = v.tax_id
WHERE t.procurement_number = '2026-001' AND l.lot_number = 2
ON CONFLICT (lot_id, bidder_company_id) DO NOTHING;

INSERT INTO bids (lot_id, bidder_company_id, amount, status, submitted_at)
SELECT l.id, c.id, v.amount, v.status::bid_status, now() - v.age
FROM lots l
JOIN tenders t ON t.id = l.tender_id
CROSS JOIN (VALUES
    ('6671000002', 10900000.00::numeric, 'won',  interval '10 days'),
    ('6671000004', 11200000.00::numeric, 'lost', interval '9 days')
) AS v(tax_id, amount, status, age)
JOIN companies c ON c.tax_id = v.tax_id
WHERE t.procurement_number = '2026-002' AND l.lot_number = 1
ON CONFLICT (lot_id, bidder_company_id) DO NOTHING;

INSERT INTO contractors (
    lot_id, contractor_company_id, winning_bid_id, contract_number,
    contract_amount, awarded_at, execution_deadline
)
SELECT b.lot_id, b.bidder_company_id, b.id,
       'CTR-' || t.procurement_number || '-' || l.lot_number,
       b.amount, now() - interval '5 days', current_date + 45
FROM bids b
JOIN lots l ON l.id = b.lot_id
JOIN tenders t ON t.id = l.tender_id
WHERE b.status = 'won'
ON CONFLICT (lot_id) DO NOTHING;

COMMIT;

