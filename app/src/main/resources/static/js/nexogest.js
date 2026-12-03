/* NexoGest · interacción mínima (sin dependencias).
   Venta: agregar y quitar productos y mostrar un total ESTIMADO.
   El precio definitivo lo fija la base de datos al registrar la venta. */
(function () {
    'use strict';
    var form = document.querySelector('[data-venta]');
    if (!form) return;

    var lineas = form.querySelector('[data-lineas]');
    var cliente = form.querySelector('[data-cliente]');
    var totalEl = form.querySelector('[data-total]');
    var molde = lineas.querySelector('[data-linea]').cloneNode(true);
    var formato = new Intl.NumberFormat('es-NI', { minimumFractionDigits: 2, maximumFractionDigits: 2 });

    function lista() {
        var op = cliente && cliente.selectedOptions[0];
        return op && op.dataset.tipo === 'Mayorista' ? 'mayorista' : 'minorista';
    }

    function calcular() {
        var total = 0, campo = lista();
        lineas.querySelectorAll('[data-linea]').forEach(function (l) {
            var op = l.querySelector('[data-producto]').selectedOptions[0];
            var cant = parseInt(l.querySelector('[data-cantidad]').value, 10);
            var precio = op ? parseFloat(op.dataset[campo]) : NaN;
            if (!isNaN(precio) && cant > 0) total += precio * cant;
        });
        totalEl.textContent = 'C$ ' + formato.format(total);
    }

    form.querySelector('[data-agregar]').addEventListener('click', function () {
        var nueva = molde.cloneNode(true);
        nueva.querySelector('[data-producto]').value = '';
        nueva.querySelector('[data-cantidad]').value = '';
        lineas.appendChild(nueva);
        nueva.querySelector('[data-producto]').focus();
    });

    lineas.addEventListener('click', function (e) {
        var b = e.target.closest('[data-quitar]');
        if (!b) return;
        var todas = lineas.querySelectorAll('[data-linea]');
        var l = b.closest('[data-linea]');
        if (todas.length > 1) { l.remove(); }
        else { l.querySelector('[data-producto]').value = ''; l.querySelector('[data-cantidad]').value = ''; }
        calcular();
    });

    form.addEventListener('input', calcular);
    form.addEventListener('change', calcular);
    calcular();
})();
