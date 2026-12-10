-- =============================================================================
-- Akoma Fitness Studio — Clean Seed Data (Migrated from data/*.csv)
-- Raw CSVs in data/ are preserved untouched as source exports.
-- Sanitization rules applied here:
--   1. Lowercase-normalize member emails; drop duplicate booking_id=95 (KWAME.O@).
--   2. Preserve phone leading zeros as VARCHAR.
--   3. Migrate legacy 9/8 overbooked row (booking_id=94, Esi Quaye on 2025-02-07)
--      as CANCELLED + class_waitlist overflow so active bookings remain 8/8.
--   4. Reconstruct baseline 2025-01-01 member_plan_history + plan_changes.csv.
--   5. Add 1 never-booked member (Q3) and 1 unbooked Feb session (Q1), plus 1
--      upcoming VIRTUAL session to prove virtual expansion without rebuild.
-- =============================================================================

BEGIN;

-- 1. Staff
INSERT INTO staff (full_name, email, role) VALUES
    ('Owner',      'owner@akomafitness.com',     'OWNER'),
    ('Esi Mensah', 'esi.staff@akomafitness.com', 'FRONT_DESK');

-- 2. Membership Plans & Effective-Dated Price History (data/plans.csv)
INSERT INTO membership_plan (plan_code, plan_name, billing_unit, included_classes) VALUES
    ('MONTHLY',       'Monthly Unlimited', 'PER_MONTH', NULL),
    ('CLASS_PACK',    '10-Class Pack',     'PER_PACK',  10),
    ('PAY_AS_YOU_GO', 'Pay As You Go',     'PER_CLASS', NULL);

INSERT INTO plan_price_history (plan_id, price_ghs, effective_from, effective_to, changed_by, changed_at, change_reason)
SELECT p.plan_id, v.price_ghs, DATE '2025-01-01', NULL, s.staff_id, TIMESTAMPTZ '2025-01-01 08:00:00+00', 'Initial 2025 rate'
FROM (VALUES
    ('MONTHLY',       200.00),
    ('CLASS_PACK',    180.00),
    ('PAY_AS_YOU_GO',  25.00)
) AS v(plan_code, price_ghs)
JOIN membership_plan p ON p.plan_code = v.plan_code
JOIN staff s ON s.email = 'owner@akomafitness.com';

-- 3. Trainers, Class Types & Rooms
INSERT INTO trainer (full_name, email, phone) VALUES
    ('Daniel K.',    NULL, NULL),
    ('Comfort A.',   NULL, NULL),
    ('Priscilla O.', NULL, NULL);

INSERT INTO class_type (class_name, description, default_capacity, default_duration_mins) VALUES
    ('HIIT',     'High-intensity interval training',      10, 60),
    ('Pilates',  'Core stability and controlled movement', 8, 60),
    ('Yoga',     'Mindful flow, mobility, and breathwork',12, 60),
    ('Spin',     'Indoor cycling endurance and sprints',  10, 60),
    ('Strength', 'Progressive resistance and conditioning',8, 60);

INSERT INTO room (room_name, max_capacity) VALUES
    ('Main Studio',  14),
    ('Cycle Studio', 12);

-- 4. Members (11 from class_bookings.csv + 1 never-booked member for Q3)
INSERT INTO member (full_name, email, phone, joined_date) VALUES
    ('Abena Osei',    'abena.o@example.com',    '0209990003', DATE '2025-01-01'),
    ('Akosua Mensah', 'akosua.m@example.com',   '0244000111', DATE '2025-01-01'),
    ('Ama Darko',     'ama.d@example.com',      '0244332211', DATE '2025-01-01'),
    ('Efua Sarpong',  'efua.s@example.com',     '0246677889', DATE '2025-01-01'),
    ('Esi Quaye',     'esi.q@example.com',      '0244880007', DATE '2025-01-01'),
    ('Kofi Adjei',    'kofi.a@example.com',     '0559911223', DATE '2025-01-01'),
    ('Kojo Anane',    'kojo.a@example.com',     '0201110002', DATE '2025-01-01'),
    ('Kwame Owusu',   'kwame.o@example.com',    '0201234567', DATE '2025-01-01'),
    ('Nana Asante',   'nana.a@example.com',     '0277001122', DATE '2025-01-01'),
    ('Yaa Boateng',   'yaa.b@example.com',      '0209988776', DATE '2025-01-01'),
    ('Yaw Antwi',     'yaw.a@example.com',      '0208765432', DATE '2025-01-01'),
    ('Ama Serwaa',    'ama.serwaa@example.com', '0245112233', DATE '2025-01-15'); -- Never-booked member (Q3)

-- 5. Member Notes (normalized out of repeating booking rows)
INSERT INTO member_note (member_id, category, note_text, recorded_by, created_at)
SELECT m.member_id, v.category, v.note_text, s.staff_id, TIMESTAMPTZ '2025-01-01 09:00:00+00'
FROM (VALUES
    ('akosua.m@example.com', 'MEDICAL',    'Knee injury, avoid high-impact moves'),
    ('esi.q@example.com',    'MEDICAL',    'Asthma, keep inhaler nearby'),
    ('nana.a@example.com',   'MEDICAL',    'Pregnant, cleared by doctor for gentle classes'),
    ('kofi.a@example.com',   'PREFERENCE', 'Prefers morning classes'),
    ('yaa.b@example.com',    'GOAL',       'Training for a 10k in April'),
    ('yaw.a@example.com',    'GOAL',       'Wants to lose 5 kg')
) AS v(email, category, note_text)
JOIN member m ON LOWER(m.email) = v.email
JOIN staff  s ON s.email = 'esi.staff@akomafitness.com';

-- 6. Member Plan History (baseline + data/plan_changes.csv)
INSERT INTO member_plan_history (member_id, plan_id, effective_from, effective_to, changed_by, changed_at, change_reason)
SELECT m.member_id, p.plan_id, v.effective_from, v.effective_to, s.staff_id, v.changed_at, v.reason
FROM (VALUES
    -- Unchanged plans
    ('abena.o@example.com',    'MONTHLY',       DATE '2025-01-01', NULL::date,        'owner@akomafitness.com',     TIMESTAMPTZ '2025-01-01 08:00:00+00', 'Initial membership'),
    ('ama.d@example.com',      'MONTHLY',       DATE '2025-01-01', NULL::date,        'owner@akomafitness.com',     TIMESTAMPTZ '2025-01-01 08:00:00+00', 'Initial membership'),
    ('efua.s@example.com',     'MONTHLY',       DATE '2025-01-01', NULL::date,        'owner@akomafitness.com',     TIMESTAMPTZ '2025-01-01 08:00:00+00', 'Initial membership'),
    ('esi.q@example.com',      'CLASS_PACK',    DATE '2025-01-01', NULL::date,        'owner@akomafitness.com',     TIMESTAMPTZ '2025-01-01 08:00:00+00', 'Initial membership'),
    ('kofi.a@example.com',     'CLASS_PACK',    DATE '2025-01-01', NULL::date,        'owner@akomafitness.com',     TIMESTAMPTZ '2025-01-01 08:00:00+00', 'Initial membership'),
    ('kojo.a@example.com',     'PAY_AS_YOU_GO', DATE '2025-01-01', NULL::date,        'owner@akomafitness.com',     TIMESTAMPTZ '2025-01-01 08:00:00+00', 'Initial membership'),
    ('nana.a@example.com',     'PAY_AS_YOU_GO', DATE '2025-01-01', NULL::date,        'owner@akomafitness.com',     TIMESTAMPTZ '2025-01-01 08:00:00+00', 'Initial membership'),
    ('yaw.a@example.com',      'CLASS_PACK',    DATE '2025-01-01', NULL::date,        'owner@akomafitness.com',     TIMESTAMPTZ '2025-01-01 08:00:00+00', 'Initial membership'),
    ('ama.serwaa@example.com', 'MONTHLY',       DATE '2025-01-15', NULL::date,        'esi.staff@akomafitness.com', TIMESTAMPTZ '2025-01-15 10:00:00+00', 'New signup (no bookings yet)'),
    -- Plan change histories from data/plan_changes.csv
    ('kwame.o@example.com',    'PAY_AS_YOU_GO', DATE '2025-01-01', DATE '2025-02-10', 'owner@akomafitness.com',     TIMESTAMPTZ '2025-01-01 08:00:00+00', 'Initial membership'),
    ('kwame.o@example.com',    'MONTHLY',       DATE '2025-02-10', NULL::date,        'esi.staff@akomafitness.com', TIMESTAMPTZ '2025-02-10 09:00:00+00', 'Upgraded per plan_changes.csv'),
    ('yaa.b@example.com',      'MONTHLY',       DATE '2025-01-01', DATE '2025-02-14', 'owner@akomafitness.com',     TIMESTAMPTZ '2025-01-01 08:00:00+00', 'Initial membership'),
    ('yaa.b@example.com',      'CLASS_PACK',    DATE '2025-02-14', NULL::date,        'owner@akomafitness.com',     TIMESTAMPTZ '2025-02-14 09:00:00+00', 'Switched per plan_changes.csv'),
    ('akosua.m@example.com',   'CLASS_PACK',    DATE '2025-01-01', DATE '2025-01-25', 'owner@akomafitness.com',     TIMESTAMPTZ '2025-01-01 08:00:00+00', 'Initial membership'),
    ('akosua.m@example.com',   'MONTHLY',       DATE '2025-01-25', NULL::date,        'esi.staff@akomafitness.com', TIMESTAMPTZ '2025-01-25 09:00:00+00', 'Switched per plan_changes.csv')
) AS v(member_email, plan_code, effective_from, effective_to, staff_email, changed_at, reason)
JOIN member          m ON LOWER(m.email) = v.member_email
JOIN membership_plan p ON p.plan_code    = v.plan_code
JOIN staff           s ON LOWER(s.email) = v.staff_email;

-- 7. Class Sessions (20 from CSV + 1 unbooked Feb session for Q1 + 1 upcoming VIRTUAL session)
INSERT INTO class_session (class_type_id, trainer_id, room_id, delivery_mode, meeting_url, starts_at, ends_at, capacity, status)
SELECT
    ct.class_type_id,
    t.trainer_id,
    r.room_id,
    v.delivery_mode,
    v.meeting_url,
    v.starts_at,
    v.starts_at + INTERVAL '60 minutes',
    v.capacity,
    v.status
FROM (VALUES
    ('Yoga',     'Comfort A.',   'Main Studio',  'IN_PERSON', NULL::text,                                   TIMESTAMPTZ '2025-01-20 07:00:00+00', 12, 'COMPLETED'),
    ('HIIT',     'Daniel K.',    'Main Studio',  'IN_PERSON', NULL::text,                                   TIMESTAMPTZ '2025-02-03 07:00:00+00', 10, 'COMPLETED'),
    ('Pilates',  'Comfort A.',   'Main Studio',  'IN_PERSON', NULL::text,                                   TIMESTAMPTZ '2025-02-04 12:00:00+00',  8, 'COMPLETED'),
    ('Yoga',     'Comfort A.',   'Main Studio',  'IN_PERSON', NULL::text,                                   TIMESTAMPTZ '2025-02-05 18:00:00+00', 12, 'COMPLETED'),
    ('Spin',     'Daniel K.',    'Cycle Studio', 'IN_PERSON', NULL::text,                                   TIMESTAMPTZ '2025-02-06 07:00:00+00', 10, 'COMPLETED'),
    ('Strength', 'Priscilla O.', 'Main Studio',  'IN_PERSON', NULL::text,                                   TIMESTAMPTZ '2025-02-07 12:00:00+00',  8, 'COMPLETED'),
    ('Yoga',     'Comfort A.',   'Main Studio',  'IN_PERSON', NULL::text,                                   TIMESTAMPTZ '2025-02-10 12:00:00+00', 12, 'COMPLETED'),
    ('Spin',     'Daniel K.',    'Cycle Studio', 'IN_PERSON', NULL::text,                                   TIMESTAMPTZ '2025-02-11 18:00:00+00', 10, 'COMPLETED'),
    ('Strength', 'Priscilla O.', 'Main Studio',  'IN_PERSON', NULL::text,                                   TIMESTAMPTZ '2025-02-12 07:00:00+00',  8, 'COMPLETED'),
    ('HIIT',     'Daniel K.',    'Main Studio',  'IN_PERSON', NULL::text,                                   TIMESTAMPTZ '2025-02-13 12:00:00+00', 10, 'COMPLETED'),
    ('Pilates',  'Comfort A.',   'Main Studio',  'IN_PERSON', NULL::text,                                   TIMESTAMPTZ '2025-02-14 18:00:00+00',  8, 'COMPLETED'),
    ('Strength', 'Priscilla O.', 'Main Studio',  'IN_PERSON', NULL::text,                                   TIMESTAMPTZ '2025-02-17 18:00:00+00',  8, 'COMPLETED'),
    ('HIIT',     'Daniel K.',    'Main Studio',  'IN_PERSON', NULL::text,                                   TIMESTAMPTZ '2025-02-18 07:00:00+00', 10, 'COMPLETED'),
    ('Pilates',  'Comfort A.',   'Main Studio',  'IN_PERSON', NULL::text,                                   TIMESTAMPTZ '2025-02-19 12:00:00+00',  8, 'COMPLETED'),
    ('Yoga',     'Comfort A.',   'Main Studio',  'IN_PERSON', NULL::text,                                   TIMESTAMPTZ '2025-02-20 18:00:00+00', 12, 'COMPLETED'),
    ('Spin',     'Daniel K.',    'Cycle Studio', 'IN_PERSON', NULL::text,                                   TIMESTAMPTZ '2025-02-21 07:00:00+00', 10, 'COMPLETED'),
    ('Pilates',  'Comfort A.',   'Main Studio',  'IN_PERSON', NULL::text,                                   TIMESTAMPTZ '2025-02-24 07:00:00+00',  8, 'COMPLETED'),
    ('Yoga',     'Comfort A.',   'Main Studio',  'IN_PERSON', NULL::text,                                   TIMESTAMPTZ '2025-02-25 12:00:00+00', 12, 'COMPLETED'),
    ('Spin',     'Daniel K.',    'Cycle Studio', 'IN_PERSON', NULL::text,                                   TIMESTAMPTZ '2025-02-26 18:00:00+00', 10, 'COMPLETED'),
    ('Strength', 'Priscilla O.', 'Main Studio',  'IN_PERSON', NULL::text,                                   TIMESTAMPTZ '2025-02-27 07:00:00+00',  8, 'COMPLETED'),
    -- Unbooked February 2025 session (tests Q1 zero-booking LEFT JOIN)
    ('Pilates',  'Comfort A.',   'Main Studio',  'IN_PERSON', NULL::text,                                   TIMESTAMPTZ '2025-02-28 12:00:00+00',  8, 'SCHEDULED'),
    -- Upcoming Virtual session (proves virtual expansion without rebuild)
    ('Yoga',     'Comfort A.',   NULL::text,     'VIRTUAL',   'https://meet.akomafitness.com/yoga-evening', TIMESTAMPTZ '2025-03-03 18:00:00+00', 30, 'SCHEDULED')
) AS v(class_name, trainer_name, room_name, delivery_mode, meeting_url, starts_at, capacity, status)
JOIN class_type ct ON ct.class_name = v.class_name
JOIN trainer    t  ON t.full_name   = v.trainer_name
LEFT JOIN room  r  ON r.room_name   = v.room_name;

-- 8. Clean Bookings (93 active + 1 cancelled legacy overflow; duplicate booking_id=95 dropped)
INSERT INTO booking (session_id, member_id, booked_at, booking_status, created_by)
SELECT cs.session_id, m.member_id, v.starts_at, v.booking_status, s.staff_id
FROM (VALUES
    ('ama.d@example.com',    'HIIT',     TIMESTAMPTZ '2025-02-03 07:00:00+00', 'CONFIRMED'), -- csv booking_id=1
    ('kwame.o@example.com',  'HIIT',     TIMESTAMPTZ '2025-02-03 07:00:00+00', 'CONFIRMED'), -- csv booking_id=2
    ('akosua.m@example.com', 'HIIT',     TIMESTAMPTZ '2025-02-03 07:00:00+00', 'CONFIRMED'), -- csv booking_id=3
    ('esi.q@example.com',    'HIIT',     TIMESTAMPTZ '2025-02-03 07:00:00+00', 'CONFIRMED'), -- csv booking_id=4
    ('yaw.a@example.com',    'HIIT',     TIMESTAMPTZ '2025-02-03 07:00:00+00', 'CONFIRMED'), -- csv booking_id=5
    ('kwame.o@example.com',  'Pilates',  TIMESTAMPTZ '2025-02-04 12:00:00+00', 'CONFIRMED'), -- csv booking_id=6 (duplicate id=95 dropped)
    ('ama.d@example.com',    'Pilates',  TIMESTAMPTZ '2025-02-04 12:00:00+00', 'CONFIRMED'), -- csv booking_id=7
    ('akosua.m@example.com', 'Pilates',  TIMESTAMPTZ '2025-02-04 12:00:00+00', 'CONFIRMED'), -- csv booking_id=8
    ('efua.s@example.com',   'Pilates',  TIMESTAMPTZ '2025-02-04 12:00:00+00', 'CONFIRMED'), -- csv booking_id=9
    ('yaw.a@example.com',    'Pilates',  TIMESTAMPTZ '2025-02-04 12:00:00+00', 'CONFIRMED'), -- csv booking_id=10
    ('esi.q@example.com',    'Yoga',     TIMESTAMPTZ '2025-02-05 18:00:00+00', 'CONFIRMED'), -- csv booking_id=11
    ('kwame.o@example.com',  'Yoga',     TIMESTAMPTZ '2025-02-05 18:00:00+00', 'CONFIRMED'), -- csv booking_id=12
    ('ama.d@example.com',    'Yoga',     TIMESTAMPTZ '2025-02-05 18:00:00+00', 'CONFIRMED'), -- csv booking_id=13
    ('yaw.a@example.com',    'Yoga',     TIMESTAMPTZ '2025-02-05 18:00:00+00', 'CONFIRMED'), -- csv booking_id=14
    ('nana.a@example.com',   'Yoga',     TIMESTAMPTZ '2025-02-05 18:00:00+00', 'CONFIRMED'), -- csv booking_id=15
    ('akosua.m@example.com', 'Yoga',     TIMESTAMPTZ '2025-02-05 18:00:00+00', 'CONFIRMED'), -- csv booking_id=16
    ('yaa.b@example.com',    'Yoga',     TIMESTAMPTZ '2025-02-05 18:00:00+00', 'CONFIRMED'), -- csv booking_id=17
    ('kofi.a@example.com',   'Yoga',     TIMESTAMPTZ '2025-02-05 18:00:00+00', 'CONFIRMED'), -- csv booking_id=18
    ('efua.s@example.com',   'Yoga',     TIMESTAMPTZ '2025-02-05 18:00:00+00', 'CONFIRMED'), -- csv booking_id=19
    ('nana.a@example.com',   'Spin',     TIMESTAMPTZ '2025-02-06 07:00:00+00', 'CONFIRMED'), -- csv booking_id=20
    ('akosua.m@example.com', 'Spin',     TIMESTAMPTZ '2025-02-06 07:00:00+00', 'CONFIRMED'), -- csv booking_id=21
    ('efua.s@example.com',   'Spin',     TIMESTAMPTZ '2025-02-06 07:00:00+00', 'CONFIRMED'), -- csv booking_id=22
    ('yaw.a@example.com',    'Spin',     TIMESTAMPTZ '2025-02-06 07:00:00+00', 'CONFIRMED'), -- csv booking_id=23
    ('ama.d@example.com',    'Spin',     TIMESTAMPTZ '2025-02-06 07:00:00+00', 'CONFIRMED'), -- csv booking_id=24
    ('kofi.a@example.com',   'Yoga',     TIMESTAMPTZ '2025-02-10 12:00:00+00', 'CONFIRMED'), -- csv booking_id=25
    ('kwame.o@example.com',  'Yoga',     TIMESTAMPTZ '2025-02-10 12:00:00+00', 'CONFIRMED'), -- csv booking_id=26
    ('yaw.a@example.com',    'Yoga',     TIMESTAMPTZ '2025-02-10 12:00:00+00', 'CONFIRMED'), -- csv booking_id=27
    ('efua.s@example.com',   'Yoga',     TIMESTAMPTZ '2025-02-10 12:00:00+00', 'CONFIRMED'), -- csv booking_id=28
    ('akosua.m@example.com', 'Yoga',     TIMESTAMPTZ '2025-02-10 12:00:00+00', 'CONFIRMED'), -- csv booking_id=29
    ('yaa.b@example.com',    'Spin',     TIMESTAMPTZ '2025-02-11 18:00:00+00', 'CONFIRMED'), -- csv booking_id=30
    ('nana.a@example.com',   'Spin',     TIMESTAMPTZ '2025-02-11 18:00:00+00', 'CONFIRMED'), -- csv booking_id=31
    ('yaw.a@example.com',    'Strength', TIMESTAMPTZ '2025-02-12 07:00:00+00', 'CONFIRMED'), -- csv booking_id=32
    ('efua.s@example.com',   'Strength', TIMESTAMPTZ '2025-02-12 07:00:00+00', 'CONFIRMED'), -- csv booking_id=33
    ('yaa.b@example.com',    'HIIT',     TIMESTAMPTZ '2025-02-13 12:00:00+00', 'CONFIRMED'), -- csv booking_id=34
    ('nana.a@example.com',   'HIIT',     TIMESTAMPTZ '2025-02-13 12:00:00+00', 'CONFIRMED'), -- csv booking_id=35
    ('efua.s@example.com',   'HIIT',     TIMESTAMPTZ '2025-02-13 12:00:00+00', 'CONFIRMED'), -- csv booking_id=36
    ('kofi.a@example.com',   'HIIT',     TIMESTAMPTZ '2025-02-13 12:00:00+00', 'CONFIRMED'), -- csv booking_id=37
    ('ama.d@example.com',    'HIIT',     TIMESTAMPTZ '2025-02-13 12:00:00+00', 'CONFIRMED'), -- csv booking_id=38
    ('ama.d@example.com',    'Pilates',  TIMESTAMPTZ '2025-02-14 18:00:00+00', 'CONFIRMED'), -- csv booking_id=39
    ('kwame.o@example.com',  'Pilates',  TIMESTAMPTZ '2025-02-14 18:00:00+00', 'CONFIRMED'), -- csv booking_id=40
    ('esi.q@example.com',    'Pilates',  TIMESTAMPTZ '2025-02-14 18:00:00+00', 'CONFIRMED'), -- csv booking_id=41
    ('nana.a@example.com',   'Pilates',  TIMESTAMPTZ '2025-02-14 18:00:00+00', 'CONFIRMED'), -- csv booking_id=42
    ('efua.s@example.com',   'Pilates',  TIMESTAMPTZ '2025-02-14 18:00:00+00', 'CONFIRMED'), -- csv booking_id=43
    ('akosua.m@example.com', 'Strength', TIMESTAMPTZ '2025-02-17 18:00:00+00', 'CONFIRMED'), -- csv booking_id=44
    ('nana.a@example.com',   'Strength', TIMESTAMPTZ '2025-02-17 18:00:00+00', 'CONFIRMED'), -- csv booking_id=45
    ('ama.d@example.com',    'Strength', TIMESTAMPTZ '2025-02-17 18:00:00+00', 'CONFIRMED'), -- csv booking_id=46
    ('efua.s@example.com',   'Strength', TIMESTAMPTZ '2025-02-17 18:00:00+00', 'CONFIRMED'), -- csv booking_id=47
    ('kwame.o@example.com',  'Strength', TIMESTAMPTZ '2025-02-17 18:00:00+00', 'CONFIRMED'), -- csv booking_id=48
    ('kofi.a@example.com',   'HIIT',     TIMESTAMPTZ '2025-02-18 07:00:00+00', 'CONFIRMED'), -- csv booking_id=49
    ('efua.s@example.com',   'HIIT',     TIMESTAMPTZ '2025-02-18 07:00:00+00', 'CONFIRMED'), -- csv booking_id=50
    ('kwame.o@example.com',  'HIIT',     TIMESTAMPTZ '2025-02-18 07:00:00+00', 'CONFIRMED'), -- csv booking_id=51
    ('yaa.b@example.com',    'HIIT',     TIMESTAMPTZ '2025-02-18 07:00:00+00', 'CONFIRMED'), -- csv booking_id=52
    ('efua.s@example.com',   'Pilates',  TIMESTAMPTZ '2025-02-19 12:00:00+00', 'CONFIRMED'), -- csv booking_id=53
    ('nana.a@example.com',   'Pilates',  TIMESTAMPTZ '2025-02-19 12:00:00+00', 'CONFIRMED'), -- csv booking_id=54
    ('akosua.m@example.com', 'Pilates',  TIMESTAMPTZ '2025-02-19 12:00:00+00', 'CONFIRMED'), -- csv booking_id=55
    ('esi.q@example.com',    'Pilates',  TIMESTAMPTZ '2025-02-19 12:00:00+00', 'CONFIRMED'), -- csv booking_id=56
    ('efua.s@example.com',   'Yoga',     TIMESTAMPTZ '2025-02-20 18:00:00+00', 'CONFIRMED'), -- csv booking_id=57
    ('esi.q@example.com',    'Yoga',     TIMESTAMPTZ '2025-02-20 18:00:00+00', 'CONFIRMED'), -- csv booking_id=58
    ('yaw.a@example.com',    'Yoga',     TIMESTAMPTZ '2025-02-20 18:00:00+00', 'CONFIRMED'), -- csv booking_id=59
    ('nana.a@example.com',   'Yoga',     TIMESTAMPTZ '2025-02-20 18:00:00+00', 'CONFIRMED'), -- csv booking_id=60
    ('akosua.m@example.com', 'Spin',     TIMESTAMPTZ '2025-02-21 07:00:00+00', 'CONFIRMED'), -- csv booking_id=61
    ('nana.a@example.com',   'Spin',     TIMESTAMPTZ '2025-02-21 07:00:00+00', 'CONFIRMED'), -- csv booking_id=62
    ('yaw.a@example.com',    'Spin',     TIMESTAMPTZ '2025-02-21 07:00:00+00', 'CONFIRMED'), -- csv booking_id=63
    ('esi.q@example.com',    'Pilates',  TIMESTAMPTZ '2025-02-24 07:00:00+00', 'CONFIRMED'), -- csv booking_id=64
    ('yaa.b@example.com',    'Pilates',  TIMESTAMPTZ '2025-02-24 07:00:00+00', 'CONFIRMED'), -- csv booking_id=65
    ('efua.s@example.com',   'Pilates',  TIMESTAMPTZ '2025-02-24 07:00:00+00', 'CONFIRMED'), -- csv booking_id=66
    ('kofi.a@example.com',   'Pilates',  TIMESTAMPTZ '2025-02-24 07:00:00+00', 'CONFIRMED'), -- csv booking_id=67
    ('yaw.a@example.com',    'Pilates',  TIMESTAMPTZ '2025-02-24 07:00:00+00', 'CONFIRMED'), -- csv booking_id=68
    ('kwame.o@example.com',  'Pilates',  TIMESTAMPTZ '2025-02-24 07:00:00+00', 'CONFIRMED'), -- csv booking_id=69
    ('akosua.m@example.com', 'Yoga',     TIMESTAMPTZ '2025-02-25 12:00:00+00', 'CONFIRMED'), -- csv booking_id=70
    ('ama.d@example.com',    'Yoga',     TIMESTAMPTZ '2025-02-25 12:00:00+00', 'CONFIRMED'), -- csv booking_id=71
    ('nana.a@example.com',   'Yoga',     TIMESTAMPTZ '2025-02-25 12:00:00+00', 'CONFIRMED'), -- csv booking_id=72
    ('esi.q@example.com',    'Yoga',     TIMESTAMPTZ '2025-02-25 12:00:00+00', 'CONFIRMED'), -- csv booking_id=73
    ('kwame.o@example.com',  'Yoga',     TIMESTAMPTZ '2025-02-25 12:00:00+00', 'CONFIRMED'), -- csv booking_id=74
    ('efua.s@example.com',   'Yoga',     TIMESTAMPTZ '2025-02-25 12:00:00+00', 'CONFIRMED'), -- csv booking_id=75
    ('kofi.a@example.com',   'Spin',     TIMESTAMPTZ '2025-02-26 18:00:00+00', 'CONFIRMED'), -- csv booking_id=76
    ('yaa.b@example.com',    'Spin',     TIMESTAMPTZ '2025-02-26 18:00:00+00', 'CONFIRMED'), -- csv booking_id=77
    ('nana.a@example.com',   'Spin',     TIMESTAMPTZ '2025-02-26 18:00:00+00', 'CONFIRMED'), -- csv booking_id=78
    ('yaa.b@example.com',    'Strength', TIMESTAMPTZ '2025-02-27 07:00:00+00', 'CONFIRMED'), -- csv booking_id=79
    ('efua.s@example.com',   'Strength', TIMESTAMPTZ '2025-02-27 07:00:00+00', 'CONFIRMED'), -- csv booking_id=80
    ('yaw.a@example.com',    'Strength', TIMESTAMPTZ '2025-02-27 07:00:00+00', 'CONFIRMED'), -- csv booking_id=81
    ('akosua.m@example.com', 'Strength', TIMESTAMPTZ '2025-02-27 07:00:00+00', 'CONFIRMED'), -- csv booking_id=82
    ('nana.a@example.com',   'Strength', TIMESTAMPTZ '2025-02-27 07:00:00+00', 'CONFIRMED'), -- csv booking_id=83
    ('kojo.a@example.com',   'Yoga',     TIMESTAMPTZ '2025-01-20 07:00:00+00', 'CONFIRMED'), -- csv booking_id=84
    ('abena.o@example.com',  'Yoga',     TIMESTAMPTZ '2025-01-20 07:00:00+00', 'CONFIRMED'), -- csv booking_id=85
    ('akosua.m@example.com', 'Strength', TIMESTAMPTZ '2025-02-07 12:00:00+00', 'CONFIRMED'), -- csv booking_id=86
    ('kwame.o@example.com',  'Strength', TIMESTAMPTZ '2025-02-07 12:00:00+00', 'CONFIRMED'), -- csv booking_id=87
    ('yaa.b@example.com',    'Strength', TIMESTAMPTZ '2025-02-07 12:00:00+00', 'CONFIRMED'), -- csv booking_id=88
    ('kofi.a@example.com',   'Strength', TIMESTAMPTZ '2025-02-07 12:00:00+00', 'CONFIRMED'), -- csv booking_id=89
    ('efua.s@example.com',   'Strength', TIMESTAMPTZ '2025-02-07 12:00:00+00', 'CONFIRMED'), -- csv booking_id=90
    ('nana.a@example.com',   'Strength', TIMESTAMPTZ '2025-02-07 12:00:00+00', 'CONFIRMED'), -- csv booking_id=91
    ('ama.d@example.com',    'Strength', TIMESTAMPTZ '2025-02-07 12:00:00+00', 'CONFIRMED'), -- csv booking_id=92
    ('yaw.a@example.com',    'Strength', TIMESTAMPTZ '2025-02-07 12:00:00+00', 'CONFIRMED'), -- csv booking_id=93
    ('esi.q@example.com',    'Strength', TIMESTAMPTZ '2025-02-07 12:00:00+00', 'CANCELLED')  -- csv booking_id=94 (9/8 overflow resolved)
) AS v(member_email, class_name, starts_at, booking_status)
JOIN member        m  ON LOWER(m.email) = v.member_email
JOIN class_type    ct ON ct.class_name  = v.class_name
JOIN class_session cs ON cs.class_type_id = ct.class_type_id AND cs.starts_at = v.starts_at
JOIN staff         s  ON s.email = 'esi.staff@akomafitness.com';

-- Add explicit audit detail for the resolved 9/8 legacy booking
UPDATE booking_audit_log bal
SET details = 'Legacy 9/8 overbooking resolved during migration; moved to class_waitlist'
FROM booking b
JOIN member m ON m.member_id = b.member_id
WHERE bal.booking_id = b.booking_id
  AND LOWER(m.email) = 'esi.q@example.com'
  AND b.booking_status = 'CANCELLED';

-- 9. Waitlist overflow record for the 9th person on 2025-02-07 Strength
INSERT INTO class_waitlist (session_id, member_id, waitlisted_at, waitlist_status, created_by)
SELECT cs.session_id, m.member_id, TIMESTAMPTZ '2025-02-07 11:30:00+00', 'EXPIRED', s.staff_id
FROM class_session cs
JOIN class_type    ct ON ct.class_type_id = cs.class_type_id
JOIN member        m  ON LOWER(m.email) = 'esi.q@example.com'
JOIN staff         s  ON s.email = 'esi.staff@akomafitness.com'
WHERE ct.class_name = 'Strength'
  AND cs.starts_at  = TIMESTAMPTZ '2025-02-07 12:00:00+00';

COMMIT;
