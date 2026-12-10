package com.akoma.fitness.model;

import java.time.OffsetDateTime;

/**
 * Domain record representing a row in the {@code class_session} table.
 */
public record ClassSession(
        Long sessionId,
        long classTypeId,
        long trainerId,
        Long roomId,
        String deliveryMode,
        String meetingUrl,
        OffsetDateTime startsAt,
        OffsetDateTime endsAt,
        int capacity,
        String status
) {
    /**
     * Convenience constructor for creating a new session before persistence assigns an ID.
     */
    public ClassSession(
            long classTypeId,
            long trainerId,
            Long roomId,
            String deliveryMode,
            String meetingUrl,
            OffsetDateTime startsAt,
            OffsetDateTime endsAt,
            int capacity,
            String status
    ) {
        this(null, classTypeId, trainerId, roomId, deliveryMode, meetingUrl, startsAt, endsAt, capacity, status);
    }

    /**
     * Returns a copy of this session with the database-assigned {@code sessionId}.
     */
    public ClassSession withId(long id) {
        return new ClassSession(
                id, classTypeId, trainerId, roomId, deliveryMode, meetingUrl, startsAt, endsAt, capacity, status
        );
    }
}
