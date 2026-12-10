-- =============================================================================
-- Akoma Fitness Studio — Business Questions & Improvement Queries
-- Reference date ("today"): 2025-02-28 ("last month" = February 2025)
-- =============================================================================

-- Q1: Lists every February 2025 class session (including unbooked ones) with active bookings and % fullness against capacity.
SELECT
    cs.session_id,
    ct.class_name,
    t.full_name AS trainer_name,
    cs.delivery_mode,
    cs.starts_at,
    COUNT(b.booking_id) AS booked_count,
    cs.capacity,
    ROUND(100.0 * COUNT(b.booking_id) / cs.capacity, 2) AS fullness_pct
FROM class_session cs
JOIN class_type ct ON ct.class_type_id = cs.class_type_id
JOIN trainer    t  ON t.trainer_id     = cs.trainer_id
LEFT JOIN booking b
    ON  b.session_id = cs.session_id
    AND b.booking_status IN ('CONFIRMED', 'ATTENDED', 'NO_SHOW')
WHERE cs.starts_at >= TIMESTAMPTZ '2025-02-01 00:00:00+00'
  AND cs.starts_at <  TIMESTAMPTZ '2025-03-01 00:00:00+00'
  AND cs.status <> 'CANCELLED'
GROUP BY cs.session_id, ct.class_name, t.full_name, cs.delivery_mode, cs.starts_at, cs.capacity
ORDER BY cs.starts_at, cs.session_id;


-- Q2: Ranks all trainers by total active bookings across February 2025 sessions (preserving trainers with zero bookings).
SELECT
    RANK() OVER (ORDER BY COUNT(b.booking_id) DESC) AS booking_rank,
    t.trainer_id,
    t.full_name AS trainer_name,
    COUNT(DISTINCT cs.session_id) AS feb_sessions_led,
    COUNT(b.booking_id)           AS feb_total_bookings
FROM trainer t
LEFT JOIN class_session cs
    ON  cs.trainer_id = t.trainer_id
    AND cs.starts_at >= TIMESTAMPTZ '2025-02-01 00:00:00+00'
    AND cs.starts_at <  TIMESTAMPTZ '2025-03-01 00:00:00+00'
    AND cs.status <> 'CANCELLED'
LEFT JOIN booking b
    ON  b.session_id = cs.session_id
    AND b.booking_status IN ('CONFIRMED', 'ATTENDED', 'NO_SHOW')
GROUP BY t.trainer_id, t.full_name
ORDER BY booking_rank, t.full_name;


-- Q3: Finds members with no active booking in the 30 days ending 2025-02-28, including members who have never booked.
SELECT
    m.member_id,
    m.full_name,
    m.email,
    m.joined_date,
    MAX(cs.starts_at) AS last_booked_session_at
FROM member m
LEFT JOIN booking b
    ON  b.member_id = m.member_id
    AND b.booking_status IN ('CONFIRMED', 'ATTENDED', 'NO_SHOW')
LEFT JOIN class_session cs
    ON  cs.session_id = b.session_id
    AND cs.starts_at <= TIMESTAMPTZ '2025-02-28 23:59:59+00'
WHERE m.is_active = TRUE
GROUP BY m.member_id, m.full_name, m.email, m.joined_date
HAVING MAX(cs.starts_at) IS NULL
    OR MAX(cs.starts_at) < TIMESTAMPTZ '2025-01-29 00:00:00+00'
ORDER BY last_booked_session_at NULLS FIRST, m.full_name;


-- Q4: Reconstructs Kwame Owusu's full booking history with session time, status, and the exact plan and rate active when he booked.
SELECT
    b.booking_id,
    ct.class_name,
    t.full_name AS trainer_name,
    cs.starts_at AS session_time,
    b.booked_at,
    b.booking_status,
    mp.plan_code AS plan_at_booking,
    pph.price_ghs AS plan_price_ghs,
    mp.billing_unit
FROM member m
JOIN booking b       ON b.member_id = m.member_id
JOIN class_session cs ON cs.session_id = b.session_id
JOIN class_type ct   ON ct.class_type_id = cs.class_type_id
JOIN trainer t       ON t.trainer_id = cs.trainer_id
JOIN member_plan_history mph
    ON  mph.member_id = m.member_id
    AND daterange(mph.effective_from, mph.effective_to, '[)') @> (b.booked_at AT TIME ZONE 'UTC')::date
JOIN membership_plan mp ON mp.plan_id = mph.plan_id
JOIN plan_price_history pph
    ON  pph.plan_id = mp.plan_id
    AND daterange(pph.effective_from, pph.effective_to, '[)') @> (b.booked_at AT TIME ZONE 'UTC')::date
WHERE LOWER(m.email) = 'kwame.o@example.com'
ORDER BY cs.starts_at, b.booking_id;


-- Q5: Looks up which membership plan and effective price Yaa Boateng held on a specific historical date (2025-02-01).
SELECT
    m.member_id,
    m.full_name,
    DATE '2025-02-01' AS lookup_date,
    mp.plan_code,
    mp.plan_name,
    pph.price_ghs,
    mph.effective_from,
    mph.effective_to
FROM member m
JOIN member_plan_history mph
    ON  mph.member_id = m.member_id
    AND daterange(mph.effective_from, mph.effective_to, '[)') @> DATE '2025-02-01'
JOIN membership_plan mp ON mp.plan_id = mph.plan_id
JOIN plan_price_history pph
    ON  pph.plan_id = mp.plan_id
    AND daterange(pph.effective_from, pph.effective_to, '[)') @> DATE '2025-02-01'
WHERE LOWER(m.email) = 'yaa.b@example.com';


-- Improvement Query: Surfaces full/waitlisted sessions and overflow demand to guide scheduling extra in-person or virtual classes.
SELECT
    cs.session_id,
    ct.class_name,
    t.full_name AS trainer_name,
    cs.starts_at,
    cs.capacity,
    COUNT(DISTINCT b.booking_id) FILTER (
        WHERE b.booking_status IN ('CONFIRMED', 'ATTENDED', 'NO_SHOW')
    ) AS active_bookings,
    COUNT(DISTINCT w.waitlist_id) AS total_waitlist_requests,
    STRING_AGG(DISTINCT m.full_name || ' (' || w.waitlist_status || ')', ', ') AS waitlisted_members
FROM class_session cs
JOIN class_type ct ON ct.class_type_id = cs.class_type_id
JOIN trainer    t  ON t.trainer_id     = cs.trainer_id
LEFT JOIN booking        b ON b.session_id = cs.session_id
LEFT JOIN class_waitlist w ON w.session_id = cs.session_id
LEFT JOIN member         m ON m.member_id  = w.member_id
GROUP BY cs.session_id, ct.class_name, t.full_name, cs.starts_at, cs.capacity
HAVING COUNT(DISTINCT w.waitlist_id) > 0
    OR COUNT(DISTINCT b.booking_id) FILTER (WHERE b.booking_status IN ('CONFIRMED', 'ATTENDED', 'NO_SHOW')) >= cs.capacity
ORDER BY cs.starts_at;
