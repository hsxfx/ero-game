// Minimal JSON Schema (2020-12 subset) validator so pack tooling has zero deps.
// Supported: type, enum, const, required, properties, additionalProperties,
// items, minItems, minimum, maximum, minLength, pattern, $ref (#/$defs/...), oneOf, anyOf.

function typeOf(v) {
  if (v === null) return 'null';
  if (Array.isArray(v)) return 'array';
  if (typeof v === 'number') return Number.isInteger(v) ? 'integer' : 'number';
  return typeof v;
}

function typeMatches(v, t) {
  const actual = typeOf(v);
  if (t === 'number') return actual === 'number' || actual === 'integer';
  return actual === t;
}

function resolveRef(root, ref) {
  if (!ref.startsWith('#/')) throw new Error(`unsupported $ref ${ref}`);
  return ref.slice(2).split('/').reduce((node, key) => {
    if (node == null || !(key in node)) throw new Error(`unresolved $ref ${ref}`);
    return node[key];
  }, root);
}

export function validate(root, schema, value, path = '$') {
  const errors = [];
  const err = (msg) => errors.push(`${path}: ${msg}`);

  if (schema.$ref) {
    errors.push(...validate(root, resolveRef(root, schema.$ref), value, path));
  }
  if (schema.type) {
    const types = Array.isArray(schema.type) ? schema.type : [schema.type];
    if (!types.some((t) => typeMatches(value, t))) {
      err(`expected ${types.join('|')}, got ${typeOf(value)}`);
      return errors;
    }
  }
  if ('const' in schema && value !== schema.const) err(`expected const ${JSON.stringify(schema.const)}`);
  if (schema.enum && !schema.enum.includes(value)) err(`expected one of ${schema.enum.join(', ')}, got ${JSON.stringify(value)}`);
  if (typeof value === 'number') {
    if (schema.minimum !== undefined && value < schema.minimum) err(`${value} < minimum ${schema.minimum}`);
    if (schema.maximum !== undefined && value > schema.maximum) err(`${value} > maximum ${schema.maximum}`);
  }
  if (typeof value === 'string') {
    if (schema.minLength !== undefined && value.length < schema.minLength) err(`shorter than ${schema.minLength}`);
    if (schema.pattern && !new RegExp(schema.pattern).test(value)) err(`"${value}" does not match ${schema.pattern}`);
  }
  if (Array.isArray(value)) {
    if (schema.minItems !== undefined && value.length < schema.minItems) err(`fewer than ${schema.minItems} items`);
    if (schema.items) value.forEach((item, i) => errors.push(...validate(root, schema.items, item, `${path}[${i}]`)));
  }
  if (typeOf(value) === 'object') {
    for (const key of schema.required ?? []) if (!(key in value)) err(`missing required "${key}"`);
    const props = schema.properties ?? {};
    for (const [key, v] of Object.entries(value)) {
      if (key in props) {
        errors.push(...validate(root, props[key], v, `${path}.${key}`));
      } else if (schema.additionalProperties === false) {
        err(`unexpected property "${key}"`);
      } else if (typeof schema.additionalProperties === 'object') {
        errors.push(...validate(root, schema.additionalProperties, v, `${path}.${key}`));
      }
    }
  }
  if (schema.oneOf) {
    const results = schema.oneOf.map((s) => validate(root, s, value, path));
    const passing = results.filter((r) => r.length === 0).length;
    if (passing !== 1) {
      const best = results.reduce((a, b) => (b.length < a.length ? b : a));
      err(`matched ${passing} of oneOf branches; closest branch errors: ${best.join('; ')}`);
    }
  }
  if (schema.anyOf) {
    const results = schema.anyOf.map((s) => validate(root, s, value, path));
    if (!results.some((r) => r.length === 0)) err('matched no anyOf branch');
  }
  return errors;
}
