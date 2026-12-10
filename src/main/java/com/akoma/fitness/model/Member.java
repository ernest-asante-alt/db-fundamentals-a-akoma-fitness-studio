package com.akoma.fitness.model;

import java.time.LocalDate;

/**
 * Domain record representing a row in the {@code member} table.
 */
public record Member(
        Long memberId,
        String fullName,
        String email,
        String phone,
        LocalDate joinedDate,
        boolean active
) {
    /**
     * Convenience constructor for creating a new member before persistence assigns an ID.
     */
    public Member(String fullName, String email, String phone, LocalDate joinedDate, boolean active) {
        this(null, fullName, email, phone, joinedDate, active);
    }

    /**
     * Returns a copy of this member with the database-assigned {@code memberId}.
     */
    public Member withId(long id) {
        return new Member(id, fullName, email, phone, joinedDate, active);
    }
}
