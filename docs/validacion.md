# Validación de FaroFur

## Repetición local

1. `bash scripts/ci.sh`: Debug, Release universal y XCTest sin abrir FaroFur. Los dobles cubren arranque en gris, cambios de energía, batería 20/25, datos ausentes y UPS, límites simultáneos, vencimiento en reposo, plazos reemplazados, horario de verano, errores de IOKit y el contrato de inicio de sesión.
2. `bash scripts/check-native-assertion.sh --run`: opcional y explícita. Un proceso de prueba de vida corta usa el adaptador real de producción. Cada ciclo comprueba línea base vacía, una única aserción de reposo del sistema (no de pantalla) y ausencia tras liberar. Usa limpieza de respaldo al fallar y no registra un ítem de inicio, no arranca la app y no ordena reposo. No equivale a la prueba de salida forzada de la app.

### Evidencia del prototipo 0.1.0

- macOS 26.1 (25B78), `arm64`, Xcode 26.1 (17B55): compilación Debug y Release, 27 pruebas sin fallos. Release contiene `arm64` y `x86_64`, ambos con mínimo 13.0.
- Sonda IOKit: 50 ciclos satisfactorios. Una sola `PreventUserIdleSystemSleep` del proceso de prueba, ninguna de pantalla y cero tras cada liberación.
- Evidencia generada bajo `.build/ci.*/` (logs y `.xcresult`) y `.build/native.*/result.log`. No se abrió la app, no se cambió la configuración del equipo y no se ejecutó el flujo de GitHub.

## Matriz de compatibilidad

| Entorno | Evidencia requerida |
| --- | --- |
| Apple Silicon, macOS 26.1 | CI local y sonda IOKit; pendiente protocolo físico y de interfaz. |
| Intel, macOS 13.x | Binario `x86_64` compilado; pendiente ejecutar la app en esa combinación si se admite. |
| Apple Silicon, macOS 13.x | Mínimo de compilación declarado; pendiente ejecutar en versión mínima y revisar IOPS, UI y SMAppService. |
| Sistemas recientes e Intel admitidos | Antes de distribuir, probar la versión más reciente admitida para cada arquitectura que se anuncie. |
| Escritorio sin batería, portátil y UPS | Cubiertos escenarios simulados; validar lecturas y cambios reales. No interpretar UPS como corriente normal sin caracterizarla. |

## Protocolo físico — requiere revisión y una Mac de prueba autorizada

Anotar modelo, arquitectura, macOS, versión/commit de FaroFur, fuente, batería, tiempos ya configurados, servicios autorizados y resultado esperado/observado. No incluir nombre del equipo, cuentas, direcciones o registros privados. No cambiar ajustes de bloqueo, privacidad o red para obtener un resultado.

1. **Control:** con FaroFur cerrado y sin sesiones remotas activas, consultar `pmset -g assertions` y anotar interferencias. Esperar el intervalo habitual de reposo más cinco minutos. Contrastar con `pmset -g log`. Si el control no duerme por una causa ajena, la comparación no es concluyente.
2. **Verde:** repetir con FaroFur activo y tapa abierta. Verificar su única aserción `PreventUserIdleSystemSleep` y ninguna de pantalla. Observar cuándo actúan el protector, el bloqueo y el apagado del monitor según la configuración habitual.
3. **Acceso:** pasada la espera, abrir desde otro dispositivo una conexión inocua a SSH o Tailscale **previamente autorizados**, cerrarla y revisar si hubo un despertar por red o si la Mac ya estaba despierta. Verificar por separado ChatGPT si está disponible. Anotar si la pantalla se encendió o la sesión se desbloqueó. No instalar, configurar ni sondear servicios no disponibles.
4. **Liberación:** repetir al apagar el interruptor, al vencer el plazo, al cerrar FaroFur y al forzar su salida en la Mac de pruebas. Confirmar ausencia de su aserción y reposo posterior conforme al control. Repetir con bloqueo manual si es necesario para aislar el efecto de seguridad.
5. **Alimentación:** alternar corriente y batería, verificar pausas, reanudación y vencimiento; repetir 50 ciclos observando que nunca haya más de una aserción propia. No descargar deliberadamente a nivel crítico. Ensayar tapa/reinicio/reposo explícito por separado, solo con recuperación local y autorización. No esperar que la app mantenga vigilia en esas condiciones.
6. **Interfaz e inicio de sesión:** comprobar Tab, Espacio, Escape y retorno de foco desde el menú, acceso a la barra por teclado, VoiceOver, claro/oscuro, alto contraste, Retina y pantallas estrechas. En un entorno autorizado para modificar ítems, comprobar apertura manual, registro, aprobación, denegación, revocación y reinicio sin restauración de la solicitud.

### Presupuesto de recursos

Con la compilación Release sin depurador, esperar dos minutos y tomar tres muestras de diez minutos en gris, amarillo y verde, panel cerrado. Registrar CPU, memoria residente, energía y despertares en Monitor de Actividad e Instruments; repetir una muestra con panel abierto. Metas provisionales: CPU media inferior al 0,5 % de un núcleo, memoria residente inferior a 60 MiB y cero despertares periódicos por consultas propias con panel cerrado. Comparar memoria antes y después de 50 ciclos. Separar el coste de FaroFur del coste de mantener despierta toda la Mac. Estos objetivos todavía no son resultados medidos.
