# SCP Cleanup Protocol (Godot 4.8)

## Что внутри

### Модели SCP (твои)
- `assets/models/scp/scp-096.glb`
- `assets/models/scp/scp-173.glb`
- `assets/models/scp/scp-682.glb`

### Модели мусора (твои)
- `assets/models/trash/scattered-litter.glb` — основной мусор
- `assets/models/trash/discarded-coffee-cup.glb` — дополнительный

### Комната
В `scenes/game/test_room.tscn`:
- Полноценная камера содержания (стены + пол + потолок)
- Bloom + туман
- Размещены SCP-096, SCP-173 и SCP-682
- 12 точек спавна мусора

## Как играть

1. Открой проект в Godot 4.8
2. Запусти (F5)
3. WASD + мышь, ЛКМ — уборка

## Что ещё можно улучшить

- Для остальных SCP (999, 131, 008 и т.д.) добавь свои .glb в `assets/models/scp/`
- Можно сделать отдельные сцены комнат под каждый объект
- Добавь больше видов мусора, просто кидай .glb в `assets/models/trash/`

## Лицензии твоих моделей

- Scattered Litter — CC BY 4.0 (vinish.dev)
- SCP модели — укажи авторов в титрах при публикации
