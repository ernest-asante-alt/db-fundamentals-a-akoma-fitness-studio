package com.akoma.fitness.dao;

import com.akoma.fitness.model.ClassSession;
import com.akoma.fitness.model.Member;
import org.junit.jupiter.api.Test;

import java.lang.reflect.Proxy;
import java.sql.Connection;
import java.sql.Date;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Types;
import java.time.LocalDate;
import java.time.OffsetDateTime;
import java.time.ZoneOffset;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * Unit tests verifying parameterized SQL usage, parameter binding, null guards, and row mapping.
 */
class DaoParameterizedContractTest {

    @Test
    void memberDaoUsesParameterizedQueriesAndValidatesInputs() throws SQLException {
        RecordingJdbc recording = new RecordingJdbc();
        MemberDao dao = new MemberDao(recording.connection());

        assertThrows(NullPointerException.class, () -> new MemberDao(null));
        assertThrows(NullPointerException.class, () -> dao.create(null));
        assertThrows(NullPointerException.class, () -> dao.update(null));
        assertThrows(IllegalArgumentException.class, () -> dao.update(
                new Member("Ama", "ama@example.com", "0244000000", LocalDate.of(2025, 2, 1), true)
        ));

        recording.nextGeneratedId = 42L;
        Member created = dao.create(new Member(
                "Ama Mensah", "Ama@Example.com", "0244000000", LocalDate.of(2025, 2, 1), true
        ));
        assertEquals(42L, created.memberId());
        assertTrue(recording.lastSql.contains("VALUES (?, LOWER(?), ?, ?, ?)"));
        assertEquals("Ama@Example.com", recording.lastParams.get(2));

        recording.rows = List.of(Map.of(
                "member_id", 42L,
                "full_name", "Ama Mensah",
                "email", "ama@example.com",
                "phone", "0244000000",
                "joined_date", Date.valueOf(LocalDate.of(2025, 2, 1)),
                "is_active", true
        ));
        Optional<Member> found = dao.findByEmail("AMA@EXAMPLE.COM");
        assertTrue(found.isPresent());
        assertEquals("ama@example.com", found.get().email());
        assertTrue(recording.lastSql.contains("WHERE LOWER(email) = LOWER(?)"));

        recording.nextUpdateCount = 1;
        assertTrue(dao.update(created));
        assertEquals(42L, recording.lastParams.get(6));

        recording.nextUpdateCount = 0;
        assertFalse(dao.deleteById(999L));
        assertEquals(999L, recording.lastParams.get(1));
    }

    @Test
    void classSessionDaoUsesParameterizedQueriesAndHandlesNullableVirtualFields() throws SQLException {
        RecordingJdbc recording = new RecordingJdbc();
        ClassSessionDao dao = new ClassSessionDao(recording.connection());

        assertThrows(NullPointerException.class, () -> new ClassSessionDao(null));
        assertThrows(NullPointerException.class, () -> dao.create(null));
        assertThrows(NullPointerException.class, () -> dao.update(null));

        OffsetDateTime start = OffsetDateTime.of(2025, 3, 10, 18, 0, 0, 0, ZoneOffset.UTC);
        OffsetDateTime end = start.plusMinutes(60);

        assertThrows(IllegalArgumentException.class, () -> dao.update(
                new ClassSession(3L, 2L, null, "VIRTUAL", "https://meet.example/1", start, end, 25, "SCHEDULED")
        ));

        recording.nextGeneratedId = 101L;
        ClassSession created = dao.create(new ClassSession(
                3L, 2L, null, "VIRTUAL", "https://meet.example/1", start, end, 25, "SCHEDULED"
        ));
        assertEquals(101L, created.sessionId());
        assertEquals(Types.BIGINT, recording.lastNullTypes.get(3));
        assertEquals("VIRTUAL", recording.lastParams.get(4));

        recording.rows = List.of(new HashMap<>(Map.of(
                "session_id", 101L,
                "class_type_id", 3L,
                "trainer_id", 2L,
                "delivery_mode", "VIRTUAL",
                "meeting_url", "https://meet.example/1",
                "starts_at", start,
                "ends_at", end,
                "capacity", 25,
                "status", "SCHEDULED"
        )));
        recording.rows.get(0).put("room_id", null);

        List<ClassSession> sessions = dao.findAll();
        assertEquals(1, sessions.size());
        assertNull(sessions.get(0).roomId());
        assertEquals("https://meet.example/1", sessions.get(0).meetingUrl());
    }

    private static final class RecordingJdbc {
        String lastSql;
        final Map<Integer, Object> lastParams = new HashMap<>();
        final Map<Integer, Integer> lastNullTypes = new HashMap<>();
        long nextGeneratedId = 1L;
        int nextUpdateCount = 1;
        List<Map<String, Object>> rows = List.of();

        Connection connection() {
            return (Connection) Proxy.newProxyInstance(
                    RecordingJdbc.class.getClassLoader(),
                    new Class<?>[]{Connection.class},
                    (proxy, method, args) -> {
                        String name = method.getName();
                        if ("createStatement".equals(name)) {
                            throw new AssertionError("Unparameterized Statement is forbidden.");
                        }
                        if ("prepareStatement".equals(name)) {
                            lastSql = (String) args[0];
                            lastParams.clear();
                            lastNullTypes.clear();
                            return preparedStatement();
                        }
                        return defaultReturn(method.getReturnType());
                    }
            );
        }

        private PreparedStatement preparedStatement() {
            return (PreparedStatement) Proxy.newProxyInstance(
                    RecordingJdbc.class.getClassLoader(),
                    new Class<?>[]{PreparedStatement.class},
                    (proxy, method, args) -> {
                        String name = method.getName();
                        if (name.startsWith("set") && args != null && args.length >= 2 && args[0] instanceof Integer idx) {
                            if ("setNull".equals(name)) {
                                lastNullTypes.put(idx, (Integer) args[1]);
                                lastParams.put(idx, null);
                            } else {
                                lastParams.put(idx, args[1]);
                            }
                            return null;
                        }
                        if ("executeUpdate".equals(name)) {
                            return nextUpdateCount;
                        }
                        if ("executeQuery".equals(name)) {
                            return resultSet(rows);
                        }
                        if ("getGeneratedKeys".equals(name)) {
                            return resultSet(List.of(Map.of("id", nextGeneratedId)));
                        }
                        return defaultReturn(method.getReturnType());
                    }
            );
        }

        private ResultSet resultSet(List<Map<String, Object>> data) {
            final int[] index = {-1};
            return (ResultSet) Proxy.newProxyInstance(
                    RecordingJdbc.class.getClassLoader(),
                    new Class<?>[]{ResultSet.class},
                    (proxy, method, args) -> {
                        String name = method.getName();
                        if ("close".equals(name)) {
                            return null;
                        }
                        if ("next".equals(name)) {
                            index[0]++;
                            return index[0] < data.size();
                        }
                        Map<String, Object> row = data.get(index[0]);
                        if ("getLong".equals(name) && args[0] instanceof Integer) {
                            return ((Number) row.values().iterator().next()).longValue();
                        }
                        if (args != null && args.length >= 1 && args[0] instanceof String col) {
                            Object val = row.get(col);
                            if ("getLong".equals(name)) {
                                return ((Number) val).longValue();
                            }
                            if ("getInt".equals(name)) {
                                return ((Number) val).intValue();
                            }
                            if ("getBoolean".equals(name)) {
                                return Boolean.TRUE.equals(val);
                            }
                            return val;
                        }
                        return defaultReturn(method.getReturnType());
                    }
            );
        }

        private static Object defaultReturn(Class<?> type) {
            if (type == boolean.class) return false;
            if (type == int.class) return 0;
            if (type == long.class) return 0L;
            return null;
        }
    }
}
