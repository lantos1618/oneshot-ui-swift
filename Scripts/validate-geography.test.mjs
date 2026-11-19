import assert from 'node:assert/strict'
import test from 'node:test'
import { validateGeography } from './validate-geography.mjs'

const map = { w: 600, h: 263, countries: [['', 'Testland', 'M1,1L2,2Z']] }
const points = [-71.2, -53.8, 30, 0]

test('accepts valid geography, including empty raw country IDs', () => {
  assert.doesNotThrow(() => validateGeography(map, points))
})

test('rejects malformed map dimensions and country rows', () => {
  assert.throws(() => validateGeography({ ...map, w: Infinity }, points), /dimensions/)
  for (const countries of [[['42', 'No path']], [['42', 'Null path', null]]]) {
    assert.throws(() => validateGeography({ ...map, countries }, points), /country entries/)
  }
})

test('rejects incomplete, missing, and non-finite globe coordinates', () => {
  for (const land of [[0], [0, ,], [0, NaN], [Infinity, 0], [0, null]]) {
    assert.throws(() => validateGeography(map, land), /finite longitude\/latitude pairs/)
  }
})
