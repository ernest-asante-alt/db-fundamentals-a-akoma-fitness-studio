package com.akoma.fitness.integration;

import com.akoma.fitness.config.DatabaseConfig;
import com.akoma.fitness.dao.ClassSessionDao;
import com.akoma.fitness.dao.MemberDao;
import com.akoma.fitness.model.ClassSession;
import com.akoma.fitness.model.Member;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.Assumptions;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import java.sql.Connection;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.time.LocalDate;
import java.time.OffsetDateTime;
import java.time.ZoneOffset;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * Integration tests against PostgreSQL verifying CRUD and database-enforced invariants.
 * Every test runs inside a rolled-back transaction so seeded studio data stays untouched.
 */
class AkomaDatabaseIntegrationTest {

    private Connection connection;

    @BeforeEach
    void setUp() {
        try {
            connection = DatabaseConfig.getConnection();
            connection.setAutoCommit(false);
        } catch (IllegalStateException | SQLException ex) {
            Assumptions.assumeTrue(false, "Skipping DB integration test (PostgreSQL unavailable): " + ex.getMessage());
        }
    }

    @AfterEach
    void tearDown() throws SQLException {
        if (connection != null) {
            try {
                connection.rollback();
            } finally {
                connection.close();
            }
        }
    }

    @Test
    void memberDaoFullCrudRoundTrip() throws SQLException {
        MemberDao dao = new MemberDao(connection);
        Member created = dao.create(new Member(
                "Test Member", "Test.Integration@Example.com", "0244009988", LocalDate.of(2025, 2, 28), true
        ));

        assertEquals("test.integration@example.com", dao.findByEmail("TEST.INTEGRATION@EXAMPLE.COM").orElseThrow().email());
        assertTrue(dao.update(new Member(
                created.memberId(), "Updated Member", created.email(), "0550001122", created.joinedDate(), false
        )));
        assertFalse(dao.findById(created.memberId()).orElseThrow().active());
        assertTrue(dao.deleteById(created.memberId()));
        assertTrue(dao.findById(created.memberId()).isEmpty());
    }

    @Test
    void classSessionDaoVirtualCrudRoundTrip() throws SQLException {
        ClassSessionDao dao = new ClassSessionDao(connection);
        OffsetDateTime start = OffsetDateTime.of(2025, 4, 1, 18, 0, 0, 0, ZoneOffset.UTC);
        ClassSession created = dao.create(new ClassSession(
                3L, 2L, null, "VIRTUAL", "https://meet.akomafitness.com/test", start, start.plusMinutes(60), 20, "SCHEDULED"
        ));

        assertEquals("VIRTUAL", dao.findById(created.sessionId()).orElseThrow().deliveryMode());
        assertTrue(dao.update(new ClassSession(
                created.sessionId(), 3L, 2L, null, "VIRTUAL", "https://meet.akomafitness.com/test2",
                start, start.plusMinutes(60), 30, "SCHEDULED"
        )));
        assertEquals(30, dao.findById(created.sessionId()).orElseThrow().capacity());
        assertTrue(dao.deleteById(created.sessionId()));
    }

    @Test
    void databaseRejectsBookingPastCapacity() throws SQLException {
        long fullStrengthSessionId = findSessionId("Strength", OffsetDateTime.of(2025, 2, 7, 12, 0, 0, 0, ZoneOffset.UTC));
        long neverBookedMemberId = new MemberDao(connection).findByEmail("ama.serwaa@example.com").orElseThrow().memberId();

        SQLException ex = assertThrows(SQLException.class, () -> insertBooking(fullStrengthSessionId, neverBookedMemberId));
        assertEquals("P0001", ex.getSQLState());
    }

    @Test
    void databaseRejectsDuplicateActiveBooking() throws SQLException {
        long pilatesSessionId = findSessionId("Pilates", OffsetDateTime.of(2025, 2, 4, 12, 0, 0, 0, ZoneOffset.UTC));
        long kwameId = new MemberDao(connection).findByEmail("kwame.o@example.com").orElseThrow().memberId();

        SQLException ex = assertThrows(SQLException.class, () -> insertBooking(pilatesSessionId, kwameId));
        assertEquals("23505", ex.getSQLState());
    }

    @Test
    void databaseRejectsTrainerDoubleBooking() {
        ClassSessionDao dao = new ClassSessionDao(connection);
        OffsetDateTime overlapStart = OffsetDateTime.of(2025, 2, 3, 7, 30, 0, 0, ZoneOffset.UTC);

        SQLException ex = assertThrows(SQLException.class, () -> dao.create(new ClassSession(
                4L, 1L, 2L, "IN_PERSON", null, overlapStart, overlapStart.plusMinutes(60), 10, "SCHEDULED"
        )));
        assertEquals("23P01", ex.getSQLState());
    }

    @Test
    void databaseRejectsRoomDoubleBooking() {
        ClassSessionDao dao = new ClassSessionDao(connection);
        OffsetDateTime overlapStart = OffsetDateTime.of(2025, 2, 3, 7, 30, 0, 0, ZoneOffset.UTC);

        SQLException ex = assertThrows(SQLException.class, () -> dao.create(new ClassSession(
                2L, 2L, 1L, "IN_PERSON", null, overlapStart, overlapStart.plusMinutes(60), 8, "SCHEDULED"
        )));
        assertEquals("23P01", ex.getSQLState());
    }

    @Test
    void databaseProtectsMemberHistoryWithOnDeleteRestrict() throws SQLException {
        MemberDao dao = new MemberDao(connection);
        long kwameId = dao.findByEmail("kwame.o@example.com").orElseThrow().memberId();

        SQLException ex = assertThrows(SQLException.class, () -> dao.deleteById(kwameId));
        assertEquals("23001", ex.getSQLState()); // PostgreSQL restrict_violation (ON DELETE RESTRICT)
    }

    private long findSessionId(String className, OffsetDateTime startsAt) throws SQLException {
        String sql = """
                SELECT cs.session_id
                FROM class_session cs
                JOIN class_type ct ON ct.class_type_id = cs.class_type_id
                WHERE ct.class_name = ? AND cs.starts_at = ?
                """;
        try (PreparedStatement ps = connection.prepareStatement(sql)) {
            ps.setString(1, className);
            ps.setObject(2, startsAt);
            try (ResultSet rs = ps.executeQuery()) {
                assertTrue(rs.next(), "Expected seeded session not found: " + className + " @ " + startsAt);
                return rs.getLong("session_id");
            }
        }
    }

    private void insertBooking(long sessionId, long memberId) throws SQLException {
        String sql = "INSERT INTO booking (session_id, member_id, booked_at, booking_status) VALUES (?, ?, NOW(), 'CONFIRMED')";
        try (PreparedStatement ps = connection.prepareStatement(sql)) {
            ps.setLong(1, sessionId);
            ps.setLong(2, memberId);
            ps.executeUpdate();
        }
    }
}
