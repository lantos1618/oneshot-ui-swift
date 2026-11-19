import assert from 'node:assert/strict'

export function validateGeography(world, land) {
  const positive = value => Number.isFinite(value) && value > 0
  assert(positive(world?.w) && positive(world?.h), 'Expected finite, positive world-map dimensions')
  assert(Array.isArray(world.countries) && world.countries.length > 0 &&
    Array.from(world.countries).every(country => Array.isArray(country) && country.length === 3 &&
      Array.from(country).every(field => typeof field === 'string')),
  'Expected world-map country entries with an ID, name and path')
  assert(Array.isArray(land) && land.length > 0 && land.length % 2 === 0 &&
    Array.from(land).every(Number.isFinite), 'Expected finite longitude/latitude pairs')
}
