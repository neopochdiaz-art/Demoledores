# Guía: probar Demoledores en Roblox Studio

El código del juego está en archivos dentro de este repositorio. Para verlo en
Roblox Studio usamos **Rojo**, un programa que copia los archivos a Studio y
los mantiene sincronizados: si cambias un archivo, Studio se actualiza solo.

Solo tienes que hacer los pasos 1 a 4 **una vez**. Después, cada vez que
quieras probar el juego, ve directo al paso 5.

Las instrucciones son para **Windows**. Si usas Mac, mira las notas 🍎.

---

## 1. Descarga el proyecto a tu ordenador

1. Instala **GitHub Desktop**: https://desktop.github.com y entra con tu cuenta de GitHub.
2. En GitHub Desktop: **File → Clone repository**, elige `neopochdiaz-art/Demoledores`
   y pulsa **Clone**. Apunta la carpeta donde lo guarda (por ejemplo
   `Documentos\GitHub\Demoledores`).
3. Arriba, en **Current branch**, elige la rama `main`.
   (Si todavía no has aceptado el cambio en GitHub, elige la rama
   `claude/project-thread-n0drji` para probarlo antes.)

## 2. Instala Rokit (el instalador de herramientas)

1. Abre el menú Inicio, escribe **PowerShell** y ábrelo.
2. Copia y pega esta línea y pulsa Enter:

   ```powershell
   Invoke-RestMethod https://raw.githubusercontent.com/rojo-rbx/rokit/main/scripts/install.ps1 | Invoke-Expression
   ```

3. Cuando termine, **cierra PowerShell** y ábrelo otra vez (si no, no encontrará Rokit).

🍎 En Mac, abre la app **Terminal** y pega:
`curl -sSf https://raw.githubusercontent.com/rojo-rbx/rokit/main/scripts/install.sh | bash`

## 3. Instala Rojo

1. Abre una terminal **dentro de la carpeta del proyecto**. La forma fácil:
   en GitHub Desktop, menú **Repository → Open in Command Prompt**
   (o en el Explorador de archivos, entra en la carpeta, escribe `powershell`
   en la barra de direcciones y pulsa Enter).
2. Escribe:

   ```
   rokit install
   ```

   Si te pregunta si confías en la herramienta, responde que sí (`y`).
3. Comprueba que funciona:

   ```
   rojo --version
   ```

   Debe decir `Rojo 7.7.1`.

## 4. Instala el plugin de Rojo en Roblox Studio

1. **Cierra Roblox Studio** si lo tienes abierto.
2. En la misma terminal escribe:

   ```
   rojo plugin install
   ```

3. Abre Roblox Studio. En la pestaña **Plugins** (o en la barra de plugins)
   tiene que aparecer un botón **Rojo**.

## 5. Conecta el proyecto con Studio (cada vez que quieras trabajar)

1. En la terminal, dentro de la carpeta del proyecto, escribe:

   ```
   rojo serve
   ```

   Déjala abierta. Pondrá algo como `Rojo server listening on port 34872`.
2. En Roblox Studio crea un sitio nuevo con la plantilla **Baseplate**.
3. Pulsa el botón **Rojo** de los plugins y luego **Connect**.
4. Si te pregunta, acepta. En el Explorer verás aparecer:
   - `ReplicatedStorage → Shared` y `Remotes`
   - `ServerScriptService → Server`
   - `StarterPlayer → StarterPlayerScripts → Client`

## 6. ¡Juega!

⚠️ Usa **tu sitio de Demoledores** (el archivo `Demoledores.rbxl`), no uno nuevo:
los modelos 3D de la ciudad y las personas (`ReplicatedStorage → Modelos` y
`Personas`) solo están guardados ahí. En un sitio vacío el juego no arranca.

1. Pulsa **Play** (o F5). Apareces en la plaza.
2. Pulsa el botón **🏗️ MI OBRA** (derecha) para ir a tu parcela y golpea el
   edificio con el mazo (clic, o toca en el móvil). Arriba ves la barra.
3. Al llegar al 100 % cobras el contrato y sale un edificio más difícil.
4. Con dinero, ve a la **🛒 TIENDA**: en el mostrador de Paco se abre el
   catálogo con los 40 mazos. Los explosivos se compran en sus pedestales.
5. Corre con **Shift**, entrena la fuerza con la **pesa** y mira tus
   estadísticas en **📊 STATS**. Tras el Palacio dorado, haz **🔁 REBIRTH**.
6. A la izquierda tienes el **🎁 regalo diario**, los **🎟️ códigos**, las
   **📜 misiones**, los **⚙️ ajustes** y los **🏆 logros**.
7. En la tienda, enfrente de Paco, **Rosa** te deja contratar **👷 obreros**
   que pican tu obra contigo.
8. Debajo del contrato verás la cuenta atrás de la **🌟 hora dorada**
   (dinero x2 durante 2 minutos cada 15).

Para probar con varios jugadores: pestaña **Test → Clients and Servers**,
elige 2 jugadores y pulsa **Start** (gasta mucha memoria: no pongas más de 2).

## 7. Publicar el juego (y que se guarde el progreso)

El progreso solo se guarda si el juego está publicado y tiene permiso:

1. **File → Publish to Roblox** y dale un nombre (por ejemplo "Demoledores").
2. **Home → Game Settings → Security** y activa
   **Enable Studio Access to API Services**. Pulsa **Save**.
3. **Game Settings → Places → (tu sitio) → Max Players = 8**: hay 8 parcelas,
   una por jugador.
4. Juega, gana dinero, para el juego y vuelve a pulsar Play: el dinero sigue ahí.

### Pases de juego e insignias (opcional)

Están preparados pero apagados (número 0). Para encenderlos, con el juego ya publicado:

1. **Pases:** en create.roblox.com → Creations → tu juego → Monetization → Passes →
   Create pass. Ponle precio y déjalo a la venta. En los tres puntos (⋯) del pase,
   "Copy Asset ID" copia su número.
2. **Insignias:** en Creations, tres puntos (⋯) de tu juego → Create Badge
   (5 gratis al día). Su número se copia igual, en Engagement → Badges.
3. **Pon los números** en `src/shared/Config.lua`: en `Config.GamePasses` cambia
   `id = 0` por el número del pase, y en `Config.Badges` el 0 de cada logro.
   Vuelve a publicar y prueba una compra antes de invitar a gente.

Si no haces esto, el juego funciona igual, pero en la ventana **Output**
verás un aviso de que no se guarda. Es normal.

## 8. Cambiar cosas del juego

Con `rojo serve` funcionando, abre `src/shared/Config.lua` con cualquier
editor (te recomendamos **Visual Studio Code**), cambia un número, guarda el
archivo y vuelve a pulsar Play en Studio. Ejemplos:

- `reward = 150` en `Config.Contracts` → cuánto paga un edificio.
- `HAMMER_CURVE` → precios y daño de todos los mazos a la vez.
- `Config.Codes` → añade códigos nuevos (copia una línea y cambia el texto).
- `Config.Rebirth` → cuánto cuesta y cuánto da cada rebirth.
- `CompletePercent = 0.8` → qué parte hay que destruir para cobrar.
- `Config.Workers` → precio, daño y velocidad de cada obrero.
- `Config.GoldenHour` → cada cuánto llega la hora dorada y cuánto multiplica.
- `Config.Achievements` → los logros y sus premios.
- `Config.Chest` → cada cuánto sale un cofre y qué premio da.
- `Config.RebirthThemes` → los estilos de edificio de cada rebirth.

⚠️ Haz los cambios de código en los archivos, **no** dentro de Studio:
Rojo copia de los archivos a Studio, y lo que edites en Studio se perderá.

---

## Problemas frecuentes

| Problema | Solución |
|---|---|
| `rokit` o `rojo` "no se reconoce como comando" | Cierra y vuelve a abrir la terminal. Si sigue, reinicia el ordenador. |
| El botón Rojo no sale en Studio | Cierra Studio, ejecuta `rojo plugin install` otra vez y vuelve a abrirlo. |
| El plugin no conecta | Comprueba que `rojo serve` sigue abierto en la terminal y que estás en la carpeta del proyecto. |
| No veo el edificio | Mira la ventana **View → Output** por si hay errores en rojo y mándamelos. |
| Va lento | Activa **⚙️ AJUSTES → Modo ligero**, o baja `MaxParts` o `DebrisLifetime` en `Config.lua`. |
| El juego no arranca y no sale nada | Falta la carpeta `ReplicatedStorage → Modelos`: abre tu archivo `Demoledores.rbxl`. |
