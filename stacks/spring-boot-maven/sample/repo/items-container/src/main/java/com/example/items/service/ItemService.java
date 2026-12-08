package com.example.items.service;

import com.example.items.domain.Item;
import java.util.Map;
import java.util.Optional;
import org.springframework.stereotype.Service;

@Service
public class ItemService {

    private final Map<String, Item> items = Map.of("1", new Item("1", "First item"));

    public Optional<Item> find(String id) {
        return Optional.ofNullable(items.get(id));
    }
}
