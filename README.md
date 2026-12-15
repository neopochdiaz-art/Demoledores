# Demoledores

Juego de Roblox: de 1 a 4 amigos aceptan contratos de demolición, rompen
edificios pieza a pieza con física real, ganan dinero y compran herramientas
más fuertes.

👉 **¿Primera vez? Lee la [guía para probar el juego](docs/GUIA.md).**

## Qué hay en el juego

- **Parcelas**: hasta 8 jugadores por servidor, cada uno con su propia obra
  (nadie más puede tocarla, y solo oyes los golpes de la parcela donde estás).
  Botones para ir a tu obra o a la tienda.

- **10 contratos** cada vez más duros: Caseta, Casa, Bloque de pisos, Torre, Hotel,
  Rascacielos de acero, Torre de cristal, Fortaleza, Megatorre y Palacio dorado.
  Cada uno desbloquea el siguiente.
- **Rangos**: de Aprendiz a **Dios de la demolición** (el objetivo final).
- **Clasificación global** en un panel gigante junto al punto de aparición.
- **Tienda física**: un edificio con escaparate donde los mazos giran. Te acercas y compras.
- **7 mazos**: madera, piedra, hierro, acero, oro, rubí y cósmico (con brillos y estelas).
- **Dinamita** y **bola de demolición** por unidades.
- **Bloque dorado** y **TNT** en cada edificio; **combos** con multiplicador.
- **Física**: bloques que se parten, cristales que estallan, derrumbes en cascada.
- **Interiores** con escaleras, habitaciones y muebles.
- **Cinemáticas**: presentación de cada contrato nuevo y cámara alrededor del derrumbe.
- Efectos, sonidos, temblor de cámara y ambiente de atardecer.
- Se guarda todo con DataStore (dinero, mazos, explosivos, nivel, récords).

## Estructura

```
default.project.json   Le dice a Rojo dónde va cada carpeta dentro de Roblox
rokit.toml             Versión de Rojo que usa el proyecto
src/
  shared/Config.lua    TODOS los números del juego (precios, daño, recompensas...)
  server/              Scripts del servidor (ServerScriptService)
    Main.server.lua      Arranca todo y prepara a cada jugador
    DataService.lua      Guardar y cargar datos
    BuildingService.lua  Edificios: construir, romper, apoyos, pagar, limpiar
    Furniture.lua        Muebles del interior
    ToolService.lua      Mazos, explosivos, golpes y compras
    ShopService.lua      La tienda física
    LeaderboardService.lua  Panel de clasificación global
  client/              Scripts del jugador (StarterPlayerScripts)
    ToolController.client.lua  Golpear al hacer clic o tocar
    Hud.client.lua             Dinero, barra de progreso, avisos y tienda
    Effects.client.lua         Partículas, sonidos, temblor, combos y celebración
```

¿Quieres cambiar algo del juego, como el precio de un mazo o la recompensa de un
edificio? Empieza por `src/shared/Config.lua`.
