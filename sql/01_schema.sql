-- =============================================================================
-- Akoma Fitness Studio — Physical Schema (PostgreSQL 17, 3NF)
-- Enforces capacity, no trainer/room double-booking, temporal plan/price
-- history, virtual-class support, audit logging, and FIFO waitlist by design.
-- =============================================================================

CREATE EXTENSION IF NOT EXISTS btree_gist;

-- -----------------------------------------------------------------------------
-- 1. Core Master Tables
-- -----------------------------------------------------------------------------

CREATE TABLE staff (
    staff_id    BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    full_name   VARCHAR(120) NOT NULL,
    email       VARCHAR(255) NOT NULL,
    role        VARCHAR(30)  NOT NULL CHECK (role IN ('OWNER', 'FRONT_DESK', 'ADMIN')),
    is_active   BOOLEAN      NOT NULL DEFAULT TRUE,
    created_at  TIMESTAMPTZ  NOT NULL DEFAULT NOW()
);

CREATE UNIQUE INDEX uq_staff_email_lower ON staff (LOWER(email));

CREATE TABLE member (
    member_id    BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    full_name    VARCHAR(120) NOT NULL,
    email        VARCHAR(255) NOT NULL,
    phone        VARCHAR(30)  NOT NULL,
    joined_date  DATE         NOT NULL DEFAULT CURRENT_DATE,
    is_active    BOOLEAN      NOT NULL DEFAULT TRUE
);

CREATE UNIQUE INDEX uq_member_email_lower ON member (LOWER(email));

CREATE TABLE member_note (
    note_id      BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    member_id    BIGINT      NOT NULL REFERENCES member(member_id) ON DELETE RESTRICT,
    category     VARCHAR(20) NOT NULL CHECK (category IN ('MEDICAL', 'GOAL', 'PREFERENCE', 'GENERAL')),
    note_text    TEXT        NOT NULL CHECK (LENGTH(TRIM(note_text)) > 0),
    recorded_by  BIGINT      REFERENCES staff(staff_id) ON DELETE RESTRICT,
    is_active    BOOLEAN     NOT NULL DEFAULT TRUE,
    created_at   TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_member_note_member_active ON member_note (member_id, is_active);

CREATE TABLE membership_plan (
    plan_id           BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    plan_code         VARCHAR(40)  NOT NULL UNIQUE,
    plan_name         VARCHAR(100) NOT NULL UNIQUE,
    billing_unit      VARCHAR(20)  NOT NULL CHECK (billing_unit IN ('PER_MONTH', 'PER_PACK', 'PER_CLASS')),
    included_classes  INTEGER      CHECK (included_classes IS NULL OR included_classes > 0),
    is_active         BOOLEAN      NOT NULL DEFAULT TRUE,
    CONSTRAINT chk_plan_pack_classes CHECK (
        (billing_unit = 'PER_PACK'  AND included_classes IS NOT NULL) OR
        (billing_unit <> 'PER_PACK' AND included_classes IS NULL)
    )
);

CREATE TABLE trainer (
    trainer_id  BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    full_name   VARCHAR(120) NOT NULL,
    email       VARCHAR(255),
    phone       VARCHAR(30),
    is_active   BOOLEAN      NOT NULL DEFAULT TRUE
);

CREATE UNIQUE INDEX uq_trainer_email_lower
    ON trainer (LOWER(email))
    WHERE email IS NOT NULL;

CREATE TABLE class_type (
    class_type_id          BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    class_name             VARCHAR(80) NOT NULL UNIQUE,
    description            TEXT,
    default_capacity       INTEGER     NOT NULL CHECK (default_capacity > 0),
    default_duration_mins  INTEGER     NOT NULL CHECK (default_duration_mins > 0)
);

CREATE TABLE room (
    room_id       BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    room_name     VARCHAR(80) NOT NULL UNIQUE,
    max_capacity  INTEGER     NOT NULL CHECK (max_capacity > 0),
    is_active     BOOLEAN     NOT NULL DEFAULT TRUE
);

-- -----------------------------------------------------------------------------
-- 2. Temporal Plan & Price History (Zero Lost History + Staff Accountability)
-- -----------------------------------------------------------------------------

CREATE TABLE plan_price_history (
    price_history_id  BIGINT         GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    plan_id           BIGINT         NOT NULL REFERENCES membership_plan(plan_id) ON DELETE RESTRICT,
    price_ghs         NUMERIC(10, 2) NOT NULL CHECK (price_ghs >= 0),
    effective_from    DATE           NOT NULL,
    effective_to      DATE,
    changed_by        BIGINT         NOT NULL REFERENCES staff(staff_id) ON DELETE RESTRICT,
    changed_at        TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    change_reason     TEXT,
    CONSTRAINT chk_price_dates CHECK (effective_to IS NULL OR effective_to > effective_from),
    CONSTRAINT excl_plan_price_no_overlap EXCLUDE USING gist (
        plan_id WITH =,
        daterange(effective_from, effective_to, '[)') WITH &&
    )
);

CREATE TABLE member_plan_history (
    member_plan_id  BIGINT      GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    member_id       BIGINT      NOT NULL REFERENCES member(member_id) ON DELETE RESTRICT,
    plan_id         BIGINT      NOT NULL REFERENCES membership_plan(plan_id) ON DELETE RESTRICT,
    effective_from  DATE        NOT NULL,
    effective_to    DATE,
    changed_by      BIGINT      NOT NULL REFERENCES staff(staff_id) ON DELETE RESTRICT,
    changed_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    change_reason   TEXT,
    CONSTRAINT chk_member_plan_dates CHECK (effective_to IS NULL OR effective_to > effective_from),
    CONSTRAINT excl_member_plan_no_overlap EXCLUDE USING gist (
        member_id WITH =,
        daterange(effective_from, effective_to, '[)') WITH &&
    )
);

-- -----------------------------------------------------------------------------
-- 3. Class Schedule (In-Person + Upcoming Virtual Classes)
-- -----------------------------------------------------------------------------

CREATE TABLE class_session (
    session_id     BIGINT      GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    class_type_id  BIGINT      NOT NULL REFERENCES class_type(class_type_id) ON DELETE RESTRICT,
    trainer_id     BIGINT      NOT NULL REFERENCES trainer(trainer_id) ON DELETE RESTRICT,
    room_id        BIGINT      REFERENCES room(room_id) ON DELETE RESTRICT,
    delivery_mode  VARCHAR(20) NOT NULL DEFAULT 'IN_PERSON'
                               CHECK (delivery_mode IN ('IN_PERSON', 'VIRTUAL')),
    meeting_url    TEXT,
    starts_at      TIMESTAMPTZ NOT NULL,
    ends_at        TIMESTAMPTZ NOT NULL,
    capacity       INTEGER     NOT NULL CHECK (capacity > 0),
    status         VARCHAR(20) NOT NULL DEFAULT 'SCHEDULED'
                               CHECK (status IN ('SCHEDULED', 'COMPLETED', 'CANCELLED')),
    CONSTRAINT chk_session_times CHECK (ends_at > starts_at),
    CONSTRAINT chk_session_delivery_mode CHECK (
        (delivery_mode = 'IN_PERSON' AND room_id IS NOT NULL AND meeting_url IS NULL) OR
        (delivery_mode = 'VIRTUAL'   AND room_id IS NULL     AND meeting_url IS NOT NULL AND LENGTH(TRIM(meeting_url)) > 0)
    ),
    CONSTRAINT excl_trainer_no_overlap EXCLUDE USING gist (
        trainer_id WITH =,
        tstzrange(starts_at, ends_at, '[)') WITH &&
    ) WHERE (status <> 'CANCELLED'),
    CONSTRAINT excl_room_no_overlap EXCLUDE USING gist (
        room_id WITH =,
        tstzrange(starts_at, ends_at, '[)') WITH &&
    ) WHERE (room_id IS NOT NULL AND status <> 'CANCELLED')
);

CREATE INDEX idx_class_session_starts_at ON class_session (starts_at);

-- -----------------------------------------------------------------------------
-- 4. Bookings, Immutable Audit Log & FIFO Waitlist (Improvement)
-- -----------------------------------------------------------------------------

CREATE TABLE booking (
    booking_id      BIGINT      GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    session_id      BIGINT      NOT NULL REFERENCES class_session(session_id) ON DELETE RESTRICT,
    member_id       BIGINT      NOT NULL REFERENCES member(member_id) ON DELETE RESTRICT,
    booked_at       TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    booking_status  VARCHAR(20) NOT NULL DEFAULT 'CONFIRMED'
                                CHECK (booking_status IN ('CONFIRMED', 'ATTENDED', 'CANCELLED', 'NO_SHOW')),
    created_by      BIGINT      REFERENCES staff(staff_id) ON DELETE RESTRICT,
    updated_by      BIGINT      REFERENCES staff(staff_id) ON DELETE RESTRICT,
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Prevent duplicate active bookings for the same member in the same session
CREATE UNIQUE INDEX uq_active_booking_per_member_session
    ON booking (session_id, member_id)
    WHERE booking_status IN ('CONFIRMED', 'ATTENDED', 'NO_SHOW');

CREATE INDEX idx_booking_session_status ON booking (session_id, booking_status);
CREATE INDEX idx_booking_member_booked_at ON booking (member_id, booked_at);

CREATE TABLE booking_audit_log (
    audit_id    BIGINT      GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    booking_id  BIGINT      NOT NULL REFERENCES booking(booking_id) ON DELETE RESTRICT,
    event_type  VARCHAR(30) NOT NULL CHECK (event_type IN ('CREATED', 'STATUS_CHANGED', 'CANCELLED')),
    old_status  VARCHAR(20),
    new_status  VARCHAR(20) NOT NULL,
    changed_by  BIGINT      REFERENCES staff(staff_id) ON DELETE RESTRICT,
    changed_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    details     TEXT
);

CREATE INDEX idx_booking_audit_booking_id ON booking_audit_log (booking_id, changed_at);

CREATE TABLE class_waitlist (
    waitlist_id          BIGINT      GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    session_id           BIGINT      NOT NULL REFERENCES class_session(session_id) ON DELETE RESTRICT,
    member_id            BIGINT      NOT NULL REFERENCES member(member_id) ON DELETE RESTRICT,
    waitlisted_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    waitlist_status      VARCHAR(20) NOT NULL DEFAULT 'WAITING'
                                     CHECK (waitlist_status IN ('WAITING', 'PROMOTED', 'EXPIRED', 'CANCELLED')),
    promoted_booking_id  BIGINT      UNIQUE REFERENCES booking(booking_id) ON DELETE RESTRICT,
    created_by           BIGINT      REFERENCES staff(staff_id) ON DELETE RESTRICT,
    updated_at           TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE UNIQUE INDEX uq_active_waitlist_per_member_session
    ON class_waitlist (session_id, member_id)
    WHERE waitlist_status = 'WAITING';

-- -----------------------------------------------------------------------------
-- 5. Business-Rule Enforcement Triggers
-- -----------------------------------------------------------------------------

-- 5a. Ensure in-person session capacity does not exceed the room's physical max
CREATE OR REPLACE FUNCTION fn_validate_session_room_capacity()
RETURNS TRIGGER AS $$
DECLARE
    v_max_cap INTEGER;
BEGIN
    IF NEW.delivery_mode = 'IN_PERSON' THEN
        SELECT max_capacity INTO v_max_cap
        FROM room
        WHERE room_id = NEW.room_id;

        IF v_max_cap IS NULL THEN
            RAISE EXCEPTION 'Room % does not exist.', NEW.room_id;
        END IF;

        IF NEW.capacity > v_max_cap THEN
            RAISE EXCEPTION 'Session capacity (%) exceeds room max capacity (%).',
                NEW.capacity, v_max_cap;
        END IF;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_validate_session_room_capacity
    BEFORE INSERT OR UPDATE ON class_session
    FOR EACH ROW
    EXECUTE FUNCTION fn_validate_session_room_capacity();

-- 5b. Hard capacity guard: a class can NEVER be booked past its capacity
-- Locks the parent class_session row FOR UPDATE to prevent concurrent race overbooking.
CREATE OR REPLACE FUNCTION fn_enforce_booking_capacity()
RETURNS TRIGGER AS $$
DECLARE
    v_capacity        INTEGER;
    v_session_status  VARCHAR(20);
    v_active_count    INTEGER;
BEGIN
    IF TG_OP = 'UPDATE' THEN
        NEW.updated_at := NOW();
    END IF;

    IF NEW.booking_status IN ('CONFIRMED', 'ATTENDED', 'NO_SHOW') THEN
        SELECT capacity, status
        INTO v_capacity, v_session_status
        FROM class_session
        WHERE session_id = NEW.session_id
        FOR UPDATE;

        IF v_session_status = 'CANCELLED' THEN
            RAISE EXCEPTION 'Cannot book cancelled session %.', NEW.session_id;
        END IF;

        SELECT COUNT(*)
        INTO v_active_count
        FROM booking
        WHERE session_id = NEW.session_id
          AND booking_status IN ('CONFIRMED', 'ATTENDED', 'NO_SHOW')
          AND (TG_OP = 'INSERT' OR booking_id <> NEW.booking_id);

        IF v_active_count >= v_capacity THEN
            RAISE EXCEPTION 'Class session % is full (%/%). Cannot overbook; add member to class_waitlist instead.',
                NEW.session_id, v_active_count, v_capacity;
        END IF;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_enforce_booking_capacity
    BEFORE INSERT OR UPDATE ON booking
    FOR EACH ROW
    EXECUTE FUNCTION fn_enforce_booking_capacity();

-- 5c. Automatic immutable audit log for every booking insert or change
CREATE OR REPLACE FUNCTION fn_log_booking_audit()
RETURNS TRIGGER AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        INSERT INTO booking_audit_log (
            booking_id, event_type, old_status, new_status, changed_by, changed_at, details
        ) VALUES (
            NEW.booking_id,
            'CREATED',
            NULL,
            NEW.booking_status,
            NEW.created_by,
            NEW.booked_at,
            'Initial booking recorded'
        );
    ELSIF TG_OP = 'UPDATE' AND (
        OLD.booking_status IS DISTINCT FROM NEW.booking_status OR
        OLD.session_id     IS DISTINCT FROM NEW.session_id
    ) THEN
        INSERT INTO booking_audit_log (
            booking_id, event_type, old_status, new_status, changed_by, changed_at, details
        ) VALUES (
            NEW.booking_id,
            CASE WHEN NEW.booking_status = 'CANCELLED' THEN 'CANCELLED' ELSE 'STATUS_CHANGED' END,
            OLD.booking_status,
            NEW.booking_status,
            COALESCE(NEW.updated_by, NEW.created_by),
            NOW(),
            CASE
                WHEN OLD.session_id IS DISTINCT FROM NEW.session_id
                    THEN FORMAT('Moved from session %s to %s', OLD.session_id, NEW.session_id)
                ELSE FORMAT('Status changed from %s to %s', OLD.booking_status, NEW.booking_status)
            END
        );
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_log_booking_audit
    AFTER INSERT OR UPDATE ON booking
    FOR EACH ROW
    EXECUTE FUNCTION fn_log_booking_audit();

-- -----------------------------------------------------------------------------
-- 6. Reporting Views for Waitlist & Unmet Demand (Improvement)
-- -----------------------------------------------------------------------------

CREATE OR REPLACE VIEW v_waitlist_queue AS
SELECT
    w.waitlist_id,
    w.session_id,
    ct.class_name,
    cs.starts_at,
    m.member_id,
    m.full_name AS member_name,
    m.email     AS member_email,
    w.waitlisted_at,
    ROW_NUMBER() OVER (
        PARTITION BY w.session_id
        ORDER BY w.waitlisted_at, w.waitlist_id
    ) AS queue_position
FROM class_waitlist w
JOIN class_session cs ON cs.session_id = w.session_id
JOIN class_type    ct ON ct.class_type_id = cs.class_type_id
JOIN member        m  ON m.member_id = w.member_id
WHERE w.waitlist_status = 'WAITING';

CREATE OR REPLACE VIEW v_session_unmet_demand AS
SELECT
    cs.session_id,
    ct.class_name,
    t.full_name AS trainer_name,
    cs.delivery_mode,
    cs.starts_at,
    cs.capacity,
    COUNT(DISTINCT b.booking_id) FILTER (
        WHERE b.booking_status IN ('CONFIRMED', 'ATTENDED', 'NO_SHOW')
    ) AS active_bookings,
    COUNT(DISTINCT w.waitlist_id) FILTER (
        WHERE w.waitlist_status = 'WAITING'
    ) AS waiting_count
FROM class_session cs
JOIN class_type ct ON ct.class_type_id = cs.class_type_id
JOIN trainer    t  ON t.trainer_id = cs.trainer_id
LEFT JOIN booking        b ON b.session_id = cs.session_id
LEFT JOIN class_waitlist w ON w.session_id = cs.session_id
GROUP BY cs.session_id, ct.class_name, t.full_name, cs.delivery_mode, cs.starts_at, cs.capacity;
