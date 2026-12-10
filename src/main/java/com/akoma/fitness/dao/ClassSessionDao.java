package com.akoma.fitness.dao;

import com.akoma.fitness.model.ClassSession;

import java.sql.Connection;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Types;
import java.time.OffsetDateTime;
import java.util.ArrayList;
import java.util.List;
import java.util.Objects;
import java.util.Optional;

/**
 * Parameterized JDBC Data-Access Object for {@link ClassSession} CRUD operations.
 */
public class ClassSessionDao {

    private static final String INSERT_SQL = """
            INSERT INTO class_session (
                class_type_id, trainer_id, room_id, delivery_mode, meeting_url,
                starts_at, ends_at, capacity, status
            )
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
            """;

    private static final String SELECT_BY_ID_SQL = """
            SELECT session_id, class_type_id, trainer_id, room_id, delivery_mode, meeting_url,
                   starts_at, ends_at, capacity, status
            FROM class_session
            WHERE session_id = ?
            """;

    private static final String SELECT_ALL_SQL = """
            SELECT session_id, class_type_id, trainer_id, room_id, delivery_mode, meeting_url,
                   starts_at, ends_at, capacity, status
            FROM class_session
            ORDER BY starts_at, session_id
            """;

    private static final String UPDATE_SQL = """
            UPDATE class_session
            SET class_type_id = ?,
                trainer_id = ?,
                room_id = ?,
                delivery_mode = ?,
                meeting_url = ?,
                starts_at = ?,
                ends_at = ?,
                capacity = ?,
                status = ?
            WHERE session_id = ?
            """;

    private static final String DELETE_SQL = """
            DELETE FROM class_session
            WHERE session_id = ?
            """;

    private final Connection connection;

    /**
     * Creates a DAO bound to an open JDBC connection managed by the caller.
     */
    public ClassSessionDao(Connection connection) {
        this.connection = Objects.requireNonNull(connection, "connection must not be null");
    }

    /**
     * Persists a new scheduled session and returns the record with its generated ID.
     */
    public ClassSession create(ClassSession session) throws SQLException {
        Objects.requireNonNull(session, "session must not be null");
        try (PreparedStatement ps = connection.prepareStatement(INSERT_SQL, new String[]{"session_id"})) {
            bindFields(ps, session);
            ps.executeUpdate();

            try (ResultSet keys = ps.getGeneratedKeys()) {
                if (!keys.next()) {
                    throw new SQLException("Inserting class_session failed; no generated session_id returned.");
                }
                return session.withId(keys.getLong(1));
            }
        }
    }

    /**
     * Finds a class session by primary key.
     */
    public Optional<ClassSession> findById(long sessionId) throws SQLException {
        try (PreparedStatement ps = connection.prepareStatement(SELECT_BY_ID_SQL)) {
            ps.setLong(1, sessionId);
            try (ResultSet rs = ps.executeQuery()) {
                return rs.next() ? Optional.of(mapRow(rs)) : Optional.empty();
            }
        }
    }

    /**
     * Returns all class sessions ordered chronologically.
     */
    public List<ClassSession> findAll() throws SQLException {
        List<ClassSession> sessions = new ArrayList<>();
        try (PreparedStatement ps = connection.prepareStatement(SELECT_ALL_SQL);
             ResultSet rs = ps.executeQuery()) {
            while (rs.next()) {
                sessions.add(mapRow(rs));
            }
        }
        return sessions;
    }

    /**
     * Updates an existing class session. Returns {@code true} if a row matched.
     */
    public boolean update(ClassSession session) throws SQLException {
        Objects.requireNonNull(session, "session must not be null");
        if (session.sessionId() == null) {
            throw new IllegalArgumentException("sessionId must not be null when updating.");
        }
        try (PreparedStatement ps = connection.prepareStatement(UPDATE_SQL)) {
            bindFields(ps, session);
            ps.setLong(10, session.sessionId());
            return ps.executeUpdate() > 0;
        }
    }

    /**
     * Deletes a class session by ID (blocked by ON DELETE RESTRICT if bookings exist).
     */
    public boolean deleteById(long sessionId) throws SQLException {
        try (PreparedStatement ps = connection.prepareStatement(DELETE_SQL)) {
            ps.setLong(1, sessionId);
            return ps.executeUpdate() > 0;
        }
    }

    private static void bindFields(PreparedStatement ps, ClassSession session) throws SQLException {
        ps.setLong(1, session.classTypeId());
        ps.setLong(2, session.trainerId());
        if (session.roomId() != null) {
            ps.setLong(3, session.roomId());
        } else {
            ps.setNull(3, Types.BIGINT);
        }
        ps.setString(4, session.deliveryMode());
        if (session.meetingUrl() != null) {
            ps.setString(5, session.meetingUrl());
        } else {
            ps.setNull(5, Types.VARCHAR);
        }
        ps.setObject(6, session.startsAt());
        ps.setObject(7, session.endsAt());
        ps.setInt(8, session.capacity());
        ps.setString(9, session.status());
    }

    private static ClassSession mapRow(ResultSet rs) throws SQLException {
        return new ClassSession(
                rs.getLong("session_id"),
                rs.getLong("class_type_id"),
                rs.getLong("trainer_id"),
                rs.getObject("room_id", Long.class),
                rs.getString("delivery_mode"),
                rs.getString("meeting_url"),
                rs.getObject("starts_at", OffsetDateTime.class),
                rs.getObject("ends_at", OffsetDateTime.class),
                rs.getInt("capacity"),
                rs.getString("status")
        );
    }
}
