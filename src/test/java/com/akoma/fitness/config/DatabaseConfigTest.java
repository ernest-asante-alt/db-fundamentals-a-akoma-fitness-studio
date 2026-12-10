package com.akoma.fitness.config;

import org.junit.jupiter.api.Test;

import java.util.Map;
import java.util.Properties;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;

class DatabaseConfigTest {

    @Test
    void resolveSettingsUsesDefaultsAndEnvPassword() {
        Properties props = new Properties();
        Map<String, String> env = Map.of("AKOMA_DB_PASSWORD", "secret");

        DatabaseConfig.Settings settings = DatabaseConfig.resolveSettings(props, env);

        assertEquals("jdbc:postgresql://localhost:5432/akoma_fitness", settings.url());
        assertEquals("postgres", settings.user());
        assertEquals("secret", settings.password());
    }

    @Test
    void resolveSettingsPrefersSystemPropertiesOverEnvironment() {
        Properties props = new Properties();
        props.setProperty("akoma.db.url", "jdbc:postgresql://localhost:5433/akoma_fitness");
        props.setProperty("akoma.db.user", "akoma_app");
        props.setProperty("akoma.db.password", "prop_secret");
        Map<String, String> env = Map.of(
                "AKOMA_DB_URL", "jdbc:postgresql://localhost:5432/other",
                "AKOMA_DB_PASSWORD", "env_secret"
        );

        DatabaseConfig.Settings settings = DatabaseConfig.resolveSettings(props, env);

        assertEquals("jdbc:postgresql://localhost:5433/akoma_fitness", settings.url());
        assertEquals("akoma_app", settings.user());
        assertEquals("prop_secret", settings.password());
    }

    @Test
    void resolveSettingsThrowsWhenPasswordMissing() {
        IllegalStateException ex = assertThrows(
                IllegalStateException.class,
                () -> DatabaseConfig.resolveSettings(new Properties(), Map.of())
        );
        assertEquals(
                "Missing database password: set environment variable AKOMA_DB_PASSWORD or system property -Dakoma.db.password",
                ex.getMessage()
        );
    }
}
