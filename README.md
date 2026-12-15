# Demoledores

Juego de Roblox: de 1 a 4 amigos aceptan contratos de demolición, rompen
edificios pieza a pieza con física real, ganan dinero y compran herramientas
más fuertes.

👉 **¿Primera vez? Lee la [guía para probar el juego](docs/GUIA.md).**

## Qué hay en esta versión (hito 1)

- Edificios que se generan solos, hecho de bloques unidos con soldaduras
  (paredes de ladrillo, ventanas de cristal, suelos de hormigón y una puerta).
- Los bloques pierden vida al golpearlos; con vida 0 se sueltan y caen.
  Si un trozo se queda sin apoyo, cae entero. Los trozos que caen rápido
  rompen lo que golpean.
- Herramienta **Mazo** (gratis) y **Mazo de acero** (300 $ en la tienda).
- Barra de progreso: al llegar al 80% destruido, el contrato se paga a todos
  los que ayudaron y aparece el siguiente edificio (3 contratos que se van
  alternando).
- Los escombros desaparecen solos a los 10 segundos (o antes, si hay demasiados)
  para que vaya bien en móvil.
- El dinero, las herramientas y los contratos completados se guardan con DataStore.
- **Efectos**: polvo, chispas, trozos, sonidos y temblor de cámara en cada golpe.
- **Combos**: cada bloque roto da dinero, y si encadenas golpes sube el multiplicador (hasta x5).
- **Dinamita** (800 $): haz clic en el edificio, se enciende la mecha y ¡BOOM!
- **Derrumbe final** con confeti y cartel de "¡DEMOLIDO!" al completar un contrato.
- **Ambiente**: atardecer con niebla y brillo, obra con vallas, conos y cartel, y una **Torre** de 5 plantas.

## Estructura

```
default.project.json   Le dice a Rojo dónde va cada carpeta dentro de Roblox
rokit.toml             Versión de Rojo que usa el proyecto
src/
  shared/Config.lua    TODOS los números del juego (precios, daño, recompensas...)
  server/              Scripts del servidor (ServerScriptService)
    Main.server.lua      Arranca todo y prepara a cada jugador
    DataService.lua      Guardar y cargar datos
    BuildingService.lua  Edificios: construir, romper, pagar, limpiar
    ToolService.lua      Mazos, golpes y tienda
  client/              Scripts del jugador (StarterPlayerScripts)
    ToolController.client.lua  Golpear al hacer clic o tocar
    Hud.client.lua             Dinero, barra de progreso, avisos y tienda
    Effects.client.lua         Partículas, sonidos, temblor, combos y celebración
```

¿Quieres cambiar algo del juego, como el precio de un mazo o la recompensa de un
edificio? Empieza por `src/shared/Config.lua`.
