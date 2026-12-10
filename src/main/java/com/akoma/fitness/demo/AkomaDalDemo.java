package com.akoma.fitness.demo;

import com.akoma.fitness.config.DatabaseConfig;
import com.akoma.fitness.dao.ClassSessionDao;
import com.akoma.fitness.dao.MemberDao;
import com.akoma.fitness.model.ClassSession;
import com.akoma.fitness.model.Member;

import java.sql.Connection;
import java.sql.SQLException;
import java.time.LocalDate;
import java.time.OffsetDateTime;
import java.time.ZoneOffset;
import java.util.List;

/**
 * Runnable demo exercising parameterized JDBC CRUD for Member and ClassSession.
 */
public final class AkomaDalDemo {

    private AkomaDalDemo() {
    }

    public static void main(String[] args) {
        try (Connection conn = DatabaseConfig.getConnection()) {
            MemberDao memberDao = new MemberDao(conn);
            ClassSessionDao sessionDao = new ClassSessionDao(conn);

            runMemberCrudDemo(memberDao);
            runClassSessionCrudDemo(sessionDao);
            System.out.println("\nAll parameterized JDBC CRUD checks completed cleanly.");
        } catch (SQLException ex) {
            System.err.printf("Database error [%s]: %s%n", ex.getSQLState(), ex.getMessage());
            System.exit(1);
        }
    }

    private static void runMemberCrudDemo(MemberDao memberDao) throws SQLException {
        System.out.println("=== 1. MemberDao CRUD Demo ===");

        // Create
        Member created = memberDao.create(new Member(
                "Kofi Boateng",
                "Kofi.Boateng@Example.com",
                "0244998877",
                LocalDate.of(2025, 2, 28),
                true
        ));
        System.out.println("Created member: " + created);

        // Read (by ID & case-insensitive email)
        Member fetched = memberDao.findById(created.memberId()).orElseThrow();
        Member byEmail = memberDao.findByEmail("kofi.boateng@example.com").orElseThrow();
        System.out.println("Read by ID / email match: " + fetched.equals(byEmail) + " -> " + fetched.email());

        List<Member> allMembers = memberDao.findAll();
        System.out.println("Total members currently in DB: " + allMembers.size());

        // Update
        Member updatedInput = new Member(
                created.memberId(),
                "Kofi Boateng Jr.",
                created.email(),
                "0551122334",
                created.joinedDate(),
                true
        );
        boolean updated = memberDao.update(updatedInput);
        Member afterUpdate = memberDao.findById(created.memberId()).orElseThrow();
        System.out.println("Updated (" + updated + "): " + afterUpdate.fullName() + " | phone=" + afterUpdate.phone());

        // Delete
        boolean deleted = memberDao.deleteById(created.memberId());
        boolean stillExists = memberDao.findById(created.memberId()).isPresent();
        System.out.println("Deleted (" + deleted + "), still exists=" + stillExists);
    }

    private static void runClassSessionCrudDemo(ClassSessionDao sessionDao) throws SQLException {
        System.out.println("\n=== 2. ClassSessionDao CRUD Demo (Virtual Session + Overlap Guard) ===");

        OffsetDateTime start = OffsetDateTime.of(2025, 3, 10, 18, 0, 0, 0, ZoneOffset.UTC);
        OffsetDateTime end = start.plusMinutes(60);

        // Create (VIRTUAL session: roomId is null, meetingUrl required)
        ClassSession created = sessionDao.create(new ClassSession(
                3L, // Yoga
                2L, // Comfort A.
                null,
                "VIRTUAL",
                "https://meet.akomafitness.com/yoga-march10",
                start,
                end,
                25,
                "SCHEDULED"
        ));
        System.out.println("Created virtual session: " + created);

        // Read
        ClassSession fetched = sessionDao.findById(created.sessionId()).orElseThrow();
        System.out.println("Read session: mode=" + fetched.deliveryMode() + ", capacity=" + fetched.capacity());
        System.out.println("Total scheduled sessions in DB: " + sessionDao.findAll().size());

        // Update
        ClassSession updatedInput = new ClassSession(
                created.sessionId(),
                created.classTypeId(),
                created.trainerId(),
                null,
                "VIRTUAL",
                "https://meet.akomafitness.com/yoga-march10-hd",
                created.startsAt(),
                created.endsAt(),
                35,
                "SCHEDULED"
        );
        boolean updated = sessionDao.update(updatedInput);
        ClassSession afterUpdate = sessionDao.findById(created.sessionId()).orElseThrow();
        System.out.println("Updated (" + updated + "): capacity=" + afterUpdate.capacity() + ", url=" + afterUpdate.meetingUrl());

        // Negative test: verify DB blocks overlapping trainer session
        try {
            sessionDao.create(new ClassSession(
                    2L, // Pilates
                    2L, // Same trainer (Comfort A.) at overlapping time
                    1L,
                    "IN_PERSON",
                    null,
                    start.plusMinutes(30),
                    end.plusMinutes(30),
                    8,
                    "SCHEDULED"
            ));
            throw new IllegalStateException("Expected exclusion constraint violation did not occur!");
        } catch (SQLException expected) {
            System.out.println("DB blocked double-booked trainer as expected [SQLSTATE "
                    + expected.getSQLState() + "]: " + expected.getMessage().split("\\R")[0]);
        }

        // Delete
        boolean deleted = sessionDao.deleteById(created.sessionId());
        boolean stillExists = sessionDao.findById(created.sessionId()).isPresent();
        System.out.println("Deleted (" + deleted + "), still exists=" + stillExists);
    }
}
