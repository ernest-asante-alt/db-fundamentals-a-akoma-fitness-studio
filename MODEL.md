# Akoma Fitness Studio — Data Model & Ambiguity Log

---

## 1. Raw Data Audit (`data/*.csv`)

| Issue | Evidence in Source Files | Business Impact |
|---|---|---|
| **Overbooked session (`9/8`)** | `Strength` (`2025-02-07 12:00`, `capacity=8`) has 9 rows (`booking_id` `86`–`94`) in `data/class_bookings.csv` (lines 87–95). | Violates the studio's #1 rule. |
| **Duplicate booking + email case bug** | Kwame Owusu booked twice into `Pilates` (`2025-02-04 12:00`): `booking_id=6` (`kwame.o@example.com`, line 7) & `booking_id=95` (`KWAME.O@example.com`, line 96). | Inflates headcount (`6/8` vs `5/8`). |
| **Overwritten plan history** | `current_plan` overwrites earlier bookings for Kwame (`PAY_AS_YOU_GO` → `MONTHLY` on `2025-02-10`, `plan_changes.csv` line 2) and Yaa (`MONTHLY` → `CLASS_PACK` on `2025-02-14`, line 3). | Breaks charge & booking dispute reconstruction. |
| **Missing entities & audit trail** | No `member`, `class_session`, `trainer`, `room`, or `staff` tables; no `booked_at`, booking status, or price/booking `changed_by`/`changed_at` (`plans.csv` lines 1–4, `class_bookings.csv` line 1). | Hides zero-booking members (Q3) and unbooked sessions (Q1); prevents auditability. |

---

## 2. Conceptual ERD (Crow's Foot)

```mermaid
erDiagram
    MEMBER ||--o{ MEMBER_NOTE : "has"
    MEMBER ||--o{ MEMBER_PLAN_HISTORY : "subscribes via"
    MEMBERSHIP_PLAN ||--o{ MEMBER_PLAN_HISTORY : "assigned in"
    MEMBERSHIP_PLAN ||--o{ PLAN_PRICE_HISTORY : "priced by"

    STAFF ||--o{ MEMBER_PLAN_HISTORY : "records"
    STAFF ||--o{ PLAN_PRICE_HISTORY : "updates"
    STAFF |o--o{ BOOKING : "processes"
    STAFF |o--o{ BOOKING_AUDIT_LOG : "performs"
    STAFF |o--o{ MEMBER_NOTE : "authors"
    STAFF |o--o{ CLASS_WAITLIST : "manages"

    CLASS_TYPE ||--o{ CLASS_SESSION : "defines"
    TRAINER ||--o{ CLASS_SESSION : "leads"
    ROOM |o--o{ CLASS_SESSION : "hosts (in-person)"

    CLASS_SESSION ||--o{ BOOKING : "receives"
    MEMBER ||--o{ BOOKING : "makes"
    BOOKING ||--|{ BOOKING_AUDIT_LOG : "audited by"

    CLASS_SESSION ||--o{ CLASS_WAITLIST : "queues overflow"
    MEMBER ||--o{ CLASS_WAITLIST : "joins"
    BOOKING |o--o| CLASS_WAITLIST : "fulfilled from"
```

---

## 3. Logical ERD (Crow's Foot, 3NF)

![Logical ERD (Crow's Foot)](erd-logical.jpg)

```mermaid
erDiagram
    STAFF {
        bigint staff_id PK
        varchar full_name
        varchar email UK
        varchar role
        boolean is_active
        timestamptz created_at
    }

    MEMBER {
        bigint member_id PK
        varchar full_name
        varchar email UK
        varchar phone
        date joined_date
        boolean is_active
    }

    MEMBER_NOTE {
        bigint note_id PK
        bigint member_id FK
        varchar category
        text note_text
        bigint recorded_by FK
        boolean is_active
        timestamptz created_at
    }

    MEMBERSHIP_PLAN {
        bigint plan_id PK
        varchar plan_code UK
        varchar plan_name UK
        varchar billing_unit
        int included_classes
        boolean is_active
    }

    PLAN_PRICE_HISTORY {
        bigint price_history_id PK
        bigint plan_id FK
        numeric price_ghs
        date effective_from
        date effective_to
        bigint changed_by FK
        timestamptz changed_at
        text change_reason
    }

    MEMBER_PLAN_HISTORY {
        bigint member_plan_id PK
        bigint member_id FK
        bigint plan_id FK
        date effective_from
        date effective_to
        bigint changed_by FK
        timestamptz changed_at
        text change_reason
    }

    TRAINER {
        bigint trainer_id PK
        varchar full_name
        varchar email UK
        varchar phone
        boolean is_active
    }

    CLASS_TYPE {
        bigint class_type_id PK
        varchar class_name UK
        text description
        int default_capacity
        int default_duration_mins
    }

    ROOM {
        bigint room_id PK
        varchar room_name UK
        int max_capacity
        boolean is_active
    }

    CLASS_SESSION {
        bigint session_id PK
        bigint class_type_id FK
        bigint trainer_id FK
        bigint room_id FK
        varchar delivery_mode
        text meeting_url
        timestamptz starts_at
        timestamptz ends_at
        int capacity
        varchar status
    }

    BOOKING {
        bigint booking_id PK
        bigint session_id FK
        bigint member_id FK
        timestamptz booked_at
        varchar booking_status
        bigint created_by FK
        bigint updated_by FK
        timestamptz updated_at
    }

    BOOKING_AUDIT_LOG {
        bigint audit_id PK
        bigint booking_id FK
        varchar event_type
        varchar old_status
        varchar new_status
        bigint changed_by FK
        timestamptz changed_at
        text details
    }

    CLASS_WAITLIST {
        bigint waitlist_id PK
        bigint session_id FK
        bigint member_id FK
        timestamptz waitlisted_at
        varchar waitlist_status
        bigint promoted_booking_id FK
        bigint created_by FK
        timestamptz updated_at
    }

    MEMBER ||--o{ MEMBER_NOTE : "member_id"
    STAFF ||--o{ MEMBER_NOTE : "recorded_by"

    MEMBER ||--o{ MEMBER_PLAN_HISTORY : "member_id"
    MEMBERSHIP_PLAN ||--o{ MEMBER_PLAN_HISTORY : "plan_id"
    STAFF ||--o{ MEMBER_PLAN_HISTORY : "changed_by"

    MEMBERSHIP_PLAN ||--o{ PLAN_PRICE_HISTORY : "plan_id"
    STAFF ||--o{ PLAN_PRICE_HISTORY : "changed_by"

    CLASS_TYPE ||--o{ CLASS_SESSION : "class_type_id"
    TRAINER ||--o{ CLASS_SESSION : "trainer_id"
    ROOM |o--o{ CLASS_SESSION : "room_id"

    CLASS_SESSION ||--o{ BOOKING : "session_id"
    MEMBER ||--o{ BOOKING : "member_id"
    STAFF |o--o{ BOOKING : "created_or_updated_by"

    BOOKING ||--|{ BOOKING_AUDIT_LOG : "booking_id"
    STAFF |o--o{ BOOKING_AUDIT_LOG : "changed_by"

    CLASS_SESSION ||--o{ CLASS_WAITLIST : "session_id"
    MEMBER ||--o{ CLASS_WAITLIST : "member_id"
    BOOKING |o--o| CLASS_WAITLIST : "promoted_booking_id"
    STAFF |o--o{ CLASS_WAITLIST : "created_by"
```

---

## 4. Normalization (3NF) & Integrity Rules

### 3NF Verification
- **1NF:** Atomic columns across all tables (no repeating rows/groups; `member_notes` split into typed rows; `billing` split into `billing_unit` + `included_classes`).
- **2NF:** Every table uses a single-column surrogate `bigint` PK, eliminating partial key dependencies.
- **3NF:** No transitive dependencies (`non-key → non-key`):
  - `MEMBER`, `TRAINER`, `CLASS_TYPE`, `ROOM`, and `MEMBERSHIP_PLAN` attributes are factored out of `BOOKING` and `CLASS_SESSION`.
  - `PLAN_PRICE_HISTORY` separates mutable time-bounded prices from `MEMBERSHIP_PLAN`.
  - `BOOKING` intentionally omits `member_plan_id`, `price_history_id`, and `charged_amount`—storing them alongside `member_id` + `booked_at` would create redundant/transitive dependencies that could drift from `MEMBER_PLAN_HISTORY` and `PLAN_PRICE_HISTORY`. Historical plan and price at booking time are resolved deterministically via `(member_id, booked_at::date)`.

### Database-Enforced Rules & Referential Actions
- **No Overbooked Classes:** `BEFORE INSERT OR UPDATE` trigger on `BOOKING` locks the parent `CLASS_SESSION` row (`FOR UPDATE`) and raises an exception if active spots (`CONFIRMED`, `ATTENDED`, `NO_SHOW`) exceed `capacity`.
- **No Duplicate Active Bookings:** Case-insensitive unique index `LOWER(email)` on `MEMBER`/`STAFF`/`TRAINER`, plus partial unique index on `BOOKING(session_id, member_id)` for active statuses.
- **No Double-Booked Trainers or Rooms:** PostgreSQL `EXCLUDE USING gist` on `CLASS_SESSION` blocking overlapping `[starts_at, ends_at)` ranges per `trainer_id` and per non-null `room_id` when `status <> 'CANCELLED'`.
- **In-Person vs. Virtual Consistency:** `CHECK` constraint enforces `IN_PERSON ⇒ room_id NOT NULL AND meeting_url IS NULL` and `VIRTUAL ⇒ room_id IS NULL AND meeting_url NOT NULL`; trigger enforces `capacity <= ROOM.max_capacity` for `IN_PERSON`.
- **No Overlapping Plan or Price Windows:** `EXCLUDE USING gist` on `daterange(effective_from, effective_to, '[)')` per `member_id` (`MEMBER_PLAN_HISTORY`) and per `plan_id` (`PLAN_PRICE_HISTORY`).
- **Referential Actions (`ON DELETE RESTRICT`):** All historical, schedule, audit, and staff FKs use `RESTRICT` (use `is_active = false` or `CANCELLED` instead of deleting), ensuring audit history can never be cascade-wiped.

---

## 5. Ambiguity Log

| # | Ambiguity / Gap | Decision | Rationale |
|---|---|---|---|
| 1 | **Missing duration & rooms:** `class_bookings.csv` only gives `class_datetime` start time and `class_capacity`. | Add `ends_at` (60 min default for CSV sessions) and `ROOM` table with `tstzrange` exclusion constraints. | Exact-timestamp uniqueness misses overlapping classes (e.g., 07:00–08:00 vs 07:30–08:30); `ROOM` enforces no room double-booking. |
| 2 | **Legacy rule violations:** `Strength` `2025-02-07 12:00` is `9/8` (`booking_id` `86`–`94`); Kwame has duplicate `id=6` & `id=95` (`KWAME.O@...`). | Lowercase-normalize emails; drop duplicate `id=95`; migrate `id=94` (Esi Quaye) as `CANCELLED` with audit reason and add her overflow request to `CLASS_WAITLIST`. | Enforces `active_bookings <= capacity` (`8/8`) from day one without silently erasing disputed history. |
| 3 | **User identity (ID vs. Email):** `plan_changes.csv` keys on email, but email casing caused duplicates and trainers lack emails. | Use surrogate `bigint` PKs (`member_id`, `staff_id`, `trainer_id`) + case-insensitive `UNIQUE` index on `LOWER(email)`. | Emails can change or be absent (trainers); surrogate PKs keep FKs immutable while unique `LOWER(email)` prevents duplicate accounts. |
| 4 | **Missing initial plan dates & `booked_at`:** `plan_changes.csv` omits initial signup dates; `class_bookings.csv` omits when bookings were made. | Use consistent `DATE` `[effective_from, effective_to)` intervals on `MEMBER_PLAN_HISTORY` and `PLAN_PRICE_HISTORY` (baseline seeded `2025-01-01`); record `BOOKING.booked_at` (legacy default = `starts_at`). | Half-open `DATE` intervals match `plan_changes.csv` granularity, answer Q5 (`2025-02-01`) on non-booking days, and join cleanly with `booked_at::date` for Q4. |
| 5 | **Cancellation & metric rules:** Brief mentions disputes, not booking lifecycle states. | Track `booking_status` (`CONFIRMED`, `ATTENDED`, `CANCELLED`, `NO_SHOW`) + trigger-populated `BOOKING_AUDIT_LOG`; only non-cancelled statuses hold capacity and count in Q1–Q3. | Soft-status + immutable audit log preserves dispute evidence while immediately freeing cancelled spots. |
| 6 | **Upcoming virtual classes:** Brief notes online classes are coming, with no schema spec. | Unify in `CLASS_SESSION` via `delivery_mode` (`IN_PERSON`/`VIRTUAL`), nullable `room_id`, `meeting_url`, and shared `capacity`. | Absorbs virtual classes with zero schema, query, or Java DAL rebuild while retaining trainer/platform capacity caps. |
| 7 | **Price history & billing scope:** `plans.csv` has current price only; no payment/invoice CSV exists. | Model `PLAN_PRICE_HISTORY` with `changed_by`/`changed_at`; defer payment-gateway ledger tables to Phase 2. | Answers who changed prices and when, and reconstructs historical rates without inventing unverified payment records. |
| 8 | **Staff vs. Trainer & free-text `changed_by`:** `plan_changes.csv` uses `"Front desk (Esi)"` / `"Owner"`; trainers lack system login info. | Normalize staff into `STAFF` (`staff_id` FKs on all audit columns), kept separate from `TRAINER`. | Prevents audit string drift while allowing external/non-admin trainers without sparse nullable role columns. |
| 9 | **Free-form `member_notes` placement:** Owner unsure between relational DB and document store. | Keep in PostgreSQL as `MEMBER_NOTE` (`category`, `note_text`, `is_active`, `recorded_by`). | Low-volume notes are needed transactionally with bookings for check-in safety (asthma, pregnancy, knee injury) without multi-DB complexity. |
| 10 | **Zero-activity records absent in CSVs:** Empty sessions and never-booked members don't appear in `class_bookings.csv`. | Model `MEMBER` and `CLASS_SESSION` independently; seed at least one unbooked Feb session and one never-booked member. | Required to test `LEFT JOIN` correctness for Q1 (empty sessions) and Q3 (never-booked members). |

---

## 6. Improvement Beyond the Brief: FIFO Session Waitlist (`CLASS_WAITLIST`)

- **Design:** A `CLASS_WAITLIST` table (`WAITING`, `PROMOTED`, `EXPIRED`, `CANCELLED`) queued by `waitlisted_at` whenever a session reaches `capacity`, paired with a partial unique index `(session_id, member_id) WHERE waitlist_status = 'WAITING'` and two reporting views (`v_waitlist_queue`, `v_session_unmet_demand` in `sql/01_schema.sql`).
- **Business Value:**
  1. **Eliminates overbooking pressure at the source:** Gives staff a sanctioned queue for the 9th person when an 8-seat class fills (directly addressing why `Strength` `2025-02-07` reached `9/8`).
  2. **Recovers lost revenue on cancellations:** Front desk sees the exact FIFO next member (`promoted_booking_id`) whenever a confirmed spot opens.
  3. **Guides virtual & schedule expansion:** Waitlist counts reveal which class types and time slots consistently overflow, telling the owner where to add an extra session or virtual overflow stream.

---

## 7. Design Rationale

### 7.1 Key Modelling, Normalization (3NF) & Audit Decisions
- **Factoring Repeating Spreadsheet Data into 3NF:** `data/class_bookings.csv` repeated member, trainer, class-type, and plan attributes on every row, creating update anomalies and hiding never-booked members and empty sessions. Separating `member`, `trainer`, `class_type`, `room`, `class_session`, `membership_plan`, and `booking` puts every entity in 3NF and makes `LEFT JOIN` reporting (Q1, Q2, Q3) accurate.
- **Preserving Temporal Plan & Price History:** Instead of overwriting `current_plan` or `price_ghs`, `member_plan_history` and `plan_price_history` store half-open `DATE` intervals (`[effective_from, effective_to)`) protected by `btree_gist` exclusion constraints (`excl_member_plan_no_overlap`, `excl_plan_price_no_overlap`) and `changed_by` / `changed_at` FKs to `staff`. `booking` deliberately avoids storing redundant `member_plan_id` or `price_ghs` columns (preventing transitive dependencies and stale snapshots), resolving historical billing cleanly via `booked_at::date` (Q4, Q5).
- **Database-Enforced Rules & Immutable Audit:** Capacity (`fn_enforce_booking_capacity` using `FOR UPDATE` row locking), trainer/room non-overlap (`excl_trainer_no_overlap`, `excl_room_no_overlap`), case-insensitive unique emails (`LOWER(email)`), `ON DELETE RESTRICT` across all historical FKs, and trigger-driven `booking_audit_log` (`fn_log_booking_audit`) guarantee that illegal bookings fail at the database boundary and disputes can always be reconstructed.

### 7.2 Absorbing Upcoming Virtual Classes Without a Rebuild
- `class_session` models `delivery_mode` (`IN_PERSON` vs. `VIRTUAL`), nullable `room_id`, and `meeting_url`, enforced by `chk_session_delivery_mode` (`IN_PERSON` requires `room_id` and forbids `meeting_url`; `VIRTUAL` requires `meeting_url` and `room_id IS NULL`).
- Because bookings, capacity limits, trainer overlap checks, waitlists, SQL reports (`Q1`–`Q5`), and `ClassSessionDao` all operate on `class_session` uniformly, launching virtual classes requires **zero schema migrations, zero new tables, and zero query rewrites**—already verified with a seeded `VIRTUAL` Yoga session and `AkomaDalDemo`.

### 7.3 Where Free-Form Member Notes Belong (PostgreSQL vs. Document Store)
- **Recommendation: Keep `member_note` in PostgreSQL**, not a separate document database (e.g., MongoDB).
- **Why:**
  1. **Transactional Safety at Check-In:** Notes include medical alerts (`"Asthma, keep inhaler nearby"`, `"Knee injury"`, `"Pregnant"`). Keeping them in PostgreSQL allows a single ACID query to join a session's roster with active medical notes—no cross-database sync bugs or eventual-consistency delays.
  2. **Scale & Operational Simplicity:** Notes are small, low-volume text records per member. Adding a second database engine for a few hundred short strings introduces unnecessary infrastructure, backup, and driver complexity for a single-studio business.
  3. **Structure Without Rigidity:** A 1-to-many `member_note` table (`category`, `note_text`, `is_active`, `recorded_by`, `created_at`) handles arbitrary note counts, categorizes safety vs. goal notes, and preserves history via `is_active = FALSE` (and PostgreSQL `JSONB` remains available on the same engine if semi-structured attributes are ever needed later).
