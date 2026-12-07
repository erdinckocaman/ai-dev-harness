package com.example.items.service;

import static org.assertj.core.api.Assertions.assertThat;

import org.junit.jupiter.api.Test;

class ItemServiceTest {

    private final ItemService itemService = new ItemService();

    @Test
    void findReturnsTheItemOfKnownId() {
        assertThat(itemService.find("1"))
            .hasValueSatisfying(item -> assertThat(item.name()).isEqualTo("First item"));
    }

    @Test
    void findReturnsNothingForUnknownId() {
        assertThat(itemService.find("unknown")).isEmpty();
    }
}
