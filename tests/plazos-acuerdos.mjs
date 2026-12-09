import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {calcularPlazo} from '../config/calcular-plazo.mjs';
const p=JSON.parse(readFileSync(new URL('../config/plazos-editoriales-2026.json',import.meta.url)));
const c=p.calendario;
assert.equal(p.vigenteDesde,null);
assert.equal(calcularPlazo('2026-12-18',1,'habil',c),'2027-01-01'); // festivo aislado sí cuenta
assert.equal(calcularPlazo('2027-03-19',1,'habil',c),'2027-04-05');
assert.equal(calcularPlazo('2027-07-15',1,'habil',c),null); // no extrapolar sin cobertura
assert.equal(calcularPlazo('2026-12-18',4,'semana_calendario',c),'2027-01-15');
assert.equal(calcularPlazo('2026-12-18',6,'semana_calendario',c),'2027-01-29');
assert.equal(calcularPlazo('2026-12-18',10,'natural',c),'2026-12-28');
assert.equal(calcularPlazo('2027-02-05',2,'habil',c),'2027-02-09'); // carnaval cuenta
console.log('Ocho comprobaciones de reglas y calendario correctas');
