package com.akoma.fitness.dao;

import com.akoma.fitness.model.Member;

import java.sql.Connection;
import java.sql.Date;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.util.ArrayList;
import java.util.List;
import java.util.Objects;
import java.util.Optional;

/**
 * Parameterized JDBC Data-Access Object for {@link Member} CRUD operations.
 */
public class MemberDao {

    private static final String INSERT_SQL = """
            INSERT INTO member (full_name, email, phone, joined_date, is_active)
            VALUES (?, LOWER(?), ?, ?, ?)
            """;

    private static final String SELECT_BY_ID_SQL = """
            SELECT member_id, full_name, email, phone, joined_date, is_active
            FROM member
            WHERE member_id = ?
            """;

    private static final String SELECT_BY_EMAIL_SQL = """
            SELECT member_id, full_name, email, phone, joined_date, is_active
            FROM member
            WHERE LOWER(email) = LOWER(?)
            """;

    private static final String SELECT_ALL_SQL = """
            SELECT member_id, full_name, email, phone, joined_date, is_active
            FROM member
            ORDER BY member_id
            """;

    private static final String UPDATE_SQL = """
            UPDATE member
            SET full_name = ?,
                email = LOWER(?),
                phone = ?,
                joined_date = ?,
                is_active = ?
            WHERE member_id = ?
            """;

    private static final String DELETE_SQL = """
            DELETE FROM member
            WHERE member_id = ?
            """;

    private final Connection connection;

    /**
     * Creates a DAO bound to an open JDBC connection managed by the caller.
     */
    public MemberDao(Connection connection) {
        this.connection = Objects.requireNonNull(connection, "connection must not be null");
    }

    /**
     * Persists a new member and returns the persisted record with its generated ID.
     */
    public Member create(Member member) throws SQLException {
        Objects.requireNonNull(member, "member must not be null");
        try (PreparedStatement ps = connection.prepareStatement(INSERT_SQL, new String[]{"member_id"})) {
            ps.setString(1, member.fullName());
            ps.setString(2, member.email());
            ps.setString(3, member.phone());
            ps.setDate(4, Date.valueOf(member.joinedDate()));
            ps.setBoolean(5, member.active());
            ps.executeUpdate();

            try (ResultSet keys = ps.getGeneratedKeys()) {
                if (!keys.next()) {
                    throw new SQLException("Inserting member failed; no generated member_id returned.");
                }
                return member.withId(keys.getLong(1));
            }
        }
    }

    /**
     * Finds a member by primary key.
     */
    public Optional<Member> findById(long memberId) throws SQLException {
        try (PreparedStatement ps = connection.prepareStatement(SELECT_BY_ID_SQL)) {
            ps.setLong(1, memberId);
            try (ResultSet rs = ps.executeQuery()) {
                return rs.next() ? Optional.of(mapRow(rs)) : Optional.empty();
            }
        }
    }

    /**
     * Finds a member by email (case-insensitive).
     */
    public Optional<Member> findByEmail(String email) throws SQLException {
        try (PreparedStatement ps = connection.prepareStatement(SELECT_BY_EMAIL_SQL)) {
            ps.setString(1, email);
            try (ResultSet rs = ps.executeQuery()) {
                return rs.next() ? Optional.of(mapRow(rs)) : Optional.empty();
            }
        }
    }

    /**
     * Returns all members ordered by {@code member_id}.
     */
    public List<Member> findAll() throws SQLException {
        List<Member> members = new ArrayList<>();
        try (PreparedStatement ps = connection.prepareStatement(SELECT_ALL_SQL);
             ResultSet rs = ps.executeQuery()) {
            while (rs.next()) {
                members.add(mapRow(rs));
            }
        }
        return members;
    }

    /**
     * Updates an existing member's mutable attributes. Returns {@code true} if a row matched.
     */
    public boolean update(Member member) throws SQLException {
        Objects.requireNonNull(member, "member must not be null");
        if (member.memberId() == null) {
            throw new IllegalArgumentException("memberId must not be null when updating.");
        }
        try (PreparedStatement ps = connection.prepareStatement(UPDATE_SQL)) {
            ps.setString(1, member.fullName());
            ps.setString(2, member.email());
            ps.setString(3, member.phone());
            ps.setDate(4, Date.valueOf(member.joinedDate()));
            ps.setBoolean(5, member.active());
            ps.setLong(6, member.memberId());
            return ps.executeUpdate() > 0;
        }
    }

    /**
     * Deletes a member by ID (blocked by ON DELETE RESTRICT if bookings/history exist).
     */
    public boolean deleteById(long memberId) throws SQLException {
        try (PreparedStatement ps = connection.prepareStatement(DELETE_SQL)) {
            ps.setLong(1, memberId);
            return ps.executeUpdate() > 0;
        }
    }

    private static Member mapRow(ResultSet rs) throws SQLException {
        return new Member(
                rs.getLong("member_id"),
                rs.getString("full_name"),
                rs.getString("email"),
                rs.getString("phone"),
                rs.getDate("joined_date").toLocalDate(),
                rs.getBoolean("is_active")
        );
    }
}
