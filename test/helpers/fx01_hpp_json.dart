import 'dart:convert';

/// Server-shaped `hpp_calculate` payloads for the FX-01 menus (docs/02 §6, mode `capacity`).
///
/// Numbers are written the way PostgreSQL/PostgREST emits them (including trailing zeros), and
/// tests decode them with `jsonDecode` so values become `double` exactly like the real client.
Map<String, dynamic> fx01EsKopiJson() => jsonDecode('''
{
  "formula_version": 1, "product_id": "prod-aren", "product_name": "Es Kopi Gula Aren",
  "period": "2026-04-01", "yield_qty": 1, "capacity_mode": "capacity",
  "ingredients": [
    {"ingredient": "Kopi Arabika", "qty_base": 18, "unit": "g", "waste_pct": 0.00, "unit_cost": 300.000000000000, "cost": 5400.000000000000},
    {"ingredient": "Susu", "qty_base": 50, "unit": "ml", "waste_pct": 0.00, "unit_cost": 80.000000000000, "cost": 4000.000000000000},
    {"ingredient": "Gula aren", "qty_base": 20, "unit": "ml", "waste_pct": 0.00, "unit_cost": 60.000000000000, "cost": 1200.000000000000},
    {"ingredient": "Air mineral", "qty_base": 30, "unit": "ml", "waste_pct": 0.00, "unit_cost": 0.500000000000, "cost": 15.000000000000},
    {"ingredient": "Es batu", "qty_base": 100, "unit": "g", "waste_pct": 0.00, "unit_cost": 5.000000000000, "cost": 500.000000000000}
  ],
  "activities": [
    {"activity": "Persiapan bahan", "cost_class": "labor", "driver": "menit", "rate": 100.000000000000, "usage_per_batch": 2, "cost": 200.000000000000},
    {"activity": "Mesin kopi", "cost_class": "overhead", "driver": "shot espresso", "rate": 300.000000000000, "usage_per_batch": 1, "cost": 300.000000000000},
    {"activity": "Pembuatan minuman", "cost_class": "labor", "driver": "menit", "rate": 250.000000000000, "usage_per_batch": 3, "cost": 750.000000000000},
    {"activity": "Pengemasan", "cost_class": "overhead", "driver": "unit", "rate": 40.000000000000, "usage_per_batch": 1, "cost": 40.000000000000}
  ],
  "material_cost": 11115.000000000000, "labor_cost": 950.000000000000, "overhead_cost": 340.000000000000,
  "batch_cost": 12405.000000000000, "unit_cost": 12405.000000000000, "warnings": []
}
''') as Map<String, dynamic>;

Map<String, dynamic> fx01LatteJson() => jsonDecode('''
{
  "formula_version": 1, "product_id": "prod-latte", "product_name": "Cafe Latte",
  "period": "2026-04-01", "yield_qty": 1, "capacity_mode": "capacity",
  "ingredients": [
    {"ingredient": "Kopi Arabika", "qty_base": 18, "unit": "g", "waste_pct": 0.00, "unit_cost": 300.000000000000, "cost": 5400.000000000000},
    {"ingredient": "Susu", "qty_base": 150, "unit": "ml", "waste_pct": 0.00, "unit_cost": 80.000000000000, "cost": 12000.000000000000},
    {"ingredient": "Sirup karamel", "qty_base": 10, "unit": "ml", "waste_pct": 0.05, "unit_cost": 120.000000000000, "cost": 1263.157894736842},
    {"ingredient": "Es batu", "qty_base": 80, "unit": "g", "waste_pct": 0.00, "unit_cost": 5.000000000000, "cost": 400.000000000000}
  ],
  "activities": [
    {"activity": "Persiapan bahan", "cost_class": "labor", "driver": "menit", "rate": 100.000000000000, "usage_per_batch": 2, "cost": 200.000000000000},
    {"activity": "Mesin kopi", "cost_class": "overhead", "driver": "shot espresso", "rate": 300.000000000000, "usage_per_batch": 1, "cost": 300.000000000000},
    {"activity": "Pembuatan minuman", "cost_class": "labor", "driver": "menit", "rate": 250.000000000000, "usage_per_batch": 3, "cost": 750.000000000000},
    {"activity": "Pengemasan", "cost_class": "overhead", "driver": "unit", "rate": 40.000000000000, "usage_per_batch": 1, "cost": 40.000000000000}
  ],
  "material_cost": 19063.157894736842, "labor_cost": 950.000000000000, "overhead_cost": 340.000000000000,
  "batch_cost": 20353.157894736842, "unit_cost": 20353.157894736842,
  "warnings": ["Pemakaian driver melebihi kapasitas pada: Mesin kopi"]
}
''') as Map<String, dynamic>;
