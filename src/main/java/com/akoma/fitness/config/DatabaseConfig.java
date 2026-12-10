package com.akoma.fitness.config;

import java.sql.Connection;
import java.sql.DriverManager;
import java.sql.SQLException;
import java.util.Map;
import java.util.Properties;

/**
 * Provides JDBC connections to the Akoma Fitness PostgreSQL database.
 */
public final class DatabaseConfig {

    private static final String DEFAULT_URL = "jdbc:postgresql://localhost:5432/akoma_fitness";
    private static final String DEFAULT_USER = "postgres";

    private DatabaseConfig() {
    }

    /**
     * Resolved JDBC connection settings.
     */
    public record Settings(String url, String user, String password) {
    }

    /**
     * Opens a new JDBC connection using {@code -Dakoma.db.*} system properties
     * or {@code AKOMA_DB_*} environment variables.
     */
    public static Connection getConnection() throws SQLException {
        Settings settings = resolveSettings(System.getProperties(), System.getenv());
        return DriverManager.getConnection(settings.url(), settings.user(), settings.password());
    }

    static Settings resolveSettings(Properties sysProps, Map<String, String> env) {
        String url = configOrDefault(sysProps, env, "akoma.db.url", "AKOMA_DB_URL", DEFAULT_URL);
        String user = configOrDefault(sysProps, env, "akoma.db.user", "AKOMA_DB_USER", DEFAULT_USER);
        String password = requireConfig(sysProps, env, "akoma.db.password", "AKOMA_DB_PASSWORD");
        return new Settings(url, user, password);
    }

    private static String configOrDefault(
            Properties sysProps,
            Map<String, String> env,
            String sysProp,
            String envVar,
            String fallback
    ) {
        String propVal = sysProps.getProperty(sysProp);
        if (propVal != null && !propVal.isBlank()) {
            return propVal;
        }
        String envVal = env.get(envVar);
        return (envVal == null || envVal.isBlank()) ? fallback : envVal;
    }

    private static String requireConfig(
            Properties sysProps,
            Map<String, String> env,
            String sysProp,
            String envVar
    ) {
        String value = configOrDefault(sysProps, env, sysProp, envVar, null);
        if (value == null) {
            throw new IllegalStateException(
                    "Missing database password: set environment variable " + envVar
                            + " or system property -D" + sysProp);
        }
        return value;
    }
}
