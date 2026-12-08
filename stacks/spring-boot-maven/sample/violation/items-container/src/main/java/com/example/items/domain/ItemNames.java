package com.example.items.domain;

import com.example.items.service.ItemService;

/**
 * The seeded violation of the sample (../../conformance.env, CHECK_RULE): a domain class that
 * uses the service layer breaks STRUCT-2.
 */
public class ItemNames {

    public String nameOf(ItemService service, String id) {
        return service.find(id).map(Item::name).orElse("");
    }
}
