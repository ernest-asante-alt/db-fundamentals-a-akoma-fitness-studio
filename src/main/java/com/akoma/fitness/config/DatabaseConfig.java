package com.akoma.fitness.config;

import java.sql.Connection;
import java.sql.DriverManager;
import java.sql.SQLException;

/**
 * Provides JDBC connections to the Akoma Fitness PostgreSQL database.
 */
public final class DatabaseConfig {

    private static final String DEFAULT_URL = "jdbc:postgresql://localhost:5432/akoma_fitness";
    private static final String DEFAULT_USER = "postgres";

    private DatabaseConfig() {
    }

    /**
     * Opens a new JDBC connection using {@code -Dakoma.db.*} system properties
     * or {@code AKOMA_DB_*} environment variables.
     */
    public static Connection getConnection() throws SQLException {
        String url = configOrDefault("akoma.db.url", "AKOMA_DB_URL", DEFAULT_URL);
        String user = configOrDefault("akoma.db.user", "AKOMA_DB_USER", DEFAULT_USER);
        String password = requireConfig("akoma.db.password", "AKOMA_DB_PASSWORD");
        return DriverManager.getConnection(url, user, password);
    }

    private static String configOrDefault(String sysProp, String envVar, String fallback) {
        String propVal = System.getProperty(sysProp);
        if (propVal != null && !propVal.isBlank()) {
            return propVal;
        }
        String envVal = System.getenv(envVar);
        return (envVal == null || envVal.isBlank()) ? fallback : envVal;
    }

    private static String requireConfig(String sysProp, String envVar) {
        String value = configOrDefault(sysProp, envVar, null);
        if (value == null) {
            throw new IllegalStateException(
                    "Missing database password: set environment variable " + envVar
                            + " or system property -D" + sysProp);
        }
        return value;
    }
}
