BEGIN;

CREATE SCHEMA IF NOT EXISTS tender_platform;
SET search_path TO tender_platform, public;

DO $$
BEGIN
    CREATE TYPE tender_status AS ENUM ('draft', 'active', 'closed', 'cancelled');
EXCEPTION
    WHEN duplicate_object THEN NULL;
END $$;

DO $$
BEGIN
    CREATE TYPE bid_status AS ENUM ('submitted', 'withdrawn', 'rejected', 'won', 'lost');
EXCEPTION
    WHEN duplicate_object THEN NULL;
END $$;

CREATE TABLE IF NOT EXISTS companies (
    id                  bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    legal_name          text NOT NULL,
    tax_id              varchar(12) NOT NULL UNIQUE,
    registration_number varchar(15),
    email               text,
    created_at          timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT companies_tax_id_format CHECK (tax_id ~ '^[0-9]{10}([0-9]{2})?$'),
    CONSTRAINT companies_email_format CHECK (email IS NULL OR position('@' IN email) > 1)
);

CREATE TABLE IF NOT EXISTS tenders (
    id                  bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    procurement_number  varchar(32) NOT NULL UNIQUE,
    customer_company_id bigint NOT NULL REFERENCES companies(id) ON DELETE RESTRICT,
    title               text NOT NULL,
    description         text,
    status              tender_status NOT NULL DEFAULT 'draft',
    published_at        timestamptz,
    submission_deadline timestamptz NOT NULL,
    closed_at           timestamptz,
    created_at          timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT tenders_deadline_after_publication CHECK (
        published_at IS NULL OR submission_deadline > published_at
    ),
    CONSTRAINT tenders_close_after_publication CHECK (
        closed_at IS NULL OR published_at IS NULL OR closed_at >= published_at
    )
);

CREATE TABLE IF NOT EXISTS lots (
    id          bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    tender_id   bigint NOT NULL REFERENCES tenders(id) ON DELETE CASCADE,
    lot_number  integer NOT NULL,
    title       text NOT NULL,
    description text,
    budget      numeric(18, 2) NOT NULL,
    currency    char(3) NOT NULL DEFAULT 'RUB',
    quantity    numeric(18, 3) NOT NULL DEFAULT 1,
    unit        varchar(64),
    UNIQUE (tender_id, lot_number),
    CONSTRAINT lots_positive_budget CHECK (budget > 0),
    CONSTRAINT lots_positive_quantity CHECK (quantity > 0),
    CONSTRAINT lots_currency_format CHECK (currency ~ '^[A-Z]{3}$')
);

CREATE TABLE IF NOT EXISTS bids (
    id                 bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    lot_id             bigint NOT NULL REFERENCES lots(id) ON DELETE CASCADE,
    bidder_company_id  bigint NOT NULL REFERENCES companies(id) ON DELETE RESTRICT,
    amount             numeric(18, 2) NOT NULL,
    status             bid_status NOT NULL DEFAULT 'submitted',
    submitted_at       timestamptz NOT NULL DEFAULT now(),
    updated_at         timestamptz NOT NULL DEFAULT now(),
    UNIQUE (lot_id, bidder_company_id),
    UNIQUE (id, lot_id, bidder_company_id),
    CONSTRAINT bids_positive_amount CHECK (amount > 0),
    CONSTRAINT bids_updated_after_submit CHECK (updated_at >= submitted_at)
);

CREATE TABLE IF NOT EXISTS contractors (
    id                    bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    lot_id                bigint NOT NULL UNIQUE REFERENCES lots(id) ON DELETE RESTRICT,
    contractor_company_id bigint NOT NULL REFERENCES companies(id) ON DELETE RESTRICT,
    winning_bid_id        bigint NOT NULL UNIQUE,
    contract_number       varchar(64) NOT NULL UNIQUE,
    contract_amount       numeric(18, 2) NOT NULL,
    awarded_at            timestamptz NOT NULL,
    execution_deadline    date NOT NULL,
    completed_at          timestamptz,
    CONSTRAINT contractors_winning_bid_fk
        FOREIGN KEY (winning_bid_id, lot_id, contractor_company_id)
        REFERENCES bids (id, lot_id, bidder_company_id)
        ON DELETE RESTRICT,
    CONSTRAINT contractors_positive_amount CHECK (contract_amount > 0),
    CONSTRAINT contractors_completion_after_award CHECK (
        completed_at IS NULL OR completed_at >= awarded_at
    )
);

-- Индексы соответствуют основным путям фильтрации и соединения.
CREATE INDEX IF NOT EXISTS idx_tenders_customer_created
    ON tenders (customer_company_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_tenders_status_deadline
    ON tenders (status, submission_deadline)
    WHERE status IN ('draft', 'active');

CREATE INDEX IF NOT EXISTS idx_lots_tender
    ON lots (tender_id);

CREATE INDEX IF NOT EXISTS idx_bids_lot_status_amount
    ON bids (lot_id, status, amount);

CREATE INDEX IF NOT EXISTS idx_bids_bidder_submitted
    ON bids (bidder_company_id, submitted_at DESC);

CREATE INDEX IF NOT EXISTS idx_contractors_company_awarded
    ON contractors (contractor_company_id, awarded_at DESC)
    INCLUDE (contract_amount, lot_id);

CREATE INDEX IF NOT EXISTS idx_contractors_awarded
    ON contractors (awarded_at DESC);

COMMIT;

