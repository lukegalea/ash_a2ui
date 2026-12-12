// Checks a story's messages against the JSON Schemas the package ships, so a story cannot show props the encoder
// could not send. The renderer is lenient by design (it ignores what it does not know), which is why it is not enough
// that a story draws.

import Ajv2020 from "ajv/dist/2020.js";

import admin from "../../priv/a2ui/admin_v1/catalog.json";
import ash from "../../priv/a2ui/v1_0/catalogs/ash_a2ui/catalog.json";
import basic from "../../priv/a2ui/v1_0/catalogs/basic/v1/catalog.json";
import common from "../../priv/a2ui/v1_0/json/common_types.json";

const COMMON = common.$id;
const ajv = new Ajv2020({strict: false, allErrors: true, validateFormats: false});

// Each catalog names the shared types by file name, relative to its own $id.
const absolute = (schema) =>
  JSON.parse(JSON.stringify(schema).replace(/"(\$ref)":"(?:[^"#]*\/)?common_types\.json/g, `"$1":"${COMMON}`));

ajv.addSchema({...absolute(common), $id: COMMON});
for (const catalog of [admin, ash, basic]) ajv.addSchema({...absolute(catalog), $id: catalog.$id});

// The shared types point at "catalog.json", the specification's name for whichever catalogs are in play.
ajv.addSchema({
  $id: new URL("catalog.json", COMMON).href,
  $defs: {anyFunction: {anyOf: [basic, ash, admin].map((catalog) => ({$ref: `${catalog.$id}#/$defs/anyFunction`}))}},
});

const catalogs = new Map([admin, basic, ash].map((catalog) => [catalog.catalogId ?? catalog.$id, catalog]));
const compiled = new Map();

function validatorFor(catalog, name) {
  const key = `${catalog.$id}#${name}`;
  if (!compiled.has(key)) {
    compiled.set(
      key,
      ajv.compile({
        allOf: [{$ref: `${COMMON}#/$defs/ComponentCommon`}, {$ref: `${catalog.$id}#/components/${name}`}],
        unevaluatedProperties: false,
      }),
    );
  }
  return compiled.get(key);
}

const DATA_KEYS = ["createSurface", "updateComponents"];

/** The schema problems in `messages`, as readable lines. Empty when every component is one its catalog allows. */
export function problemsIn(messages) {
  const problems = [];
  for (const message of messages) {
    const body = DATA_KEYS.map((key) => message[key]).find(Boolean);
    const components = body?.components ?? [];
    for (const component of components) {
      const id = component["@catalogId"] ?? body.catalogId ?? admin.$id;
      const catalog = catalogs.get(id);
      if (!catalog) {
        problems.push(`${component.id}: no catalog ${id}`);
      } else if (!catalog.components?.[component.component]) {
        problems.push(`${component.id}: ${component.component} is not in ${id}`);
      } else {
        const allowed = catalog.components[component.component].allowedParents;
        const parent = components.find(({children}) => Array.isArray(children) && children.includes(component.id));
        if (allowed && component.id !== "root" && parent && !allowed.includes(parent.component)) {
          problems.push(`${component.id}: ${component.component} may not sit in ${parent.component}, only in ${allowed}`);
        }
        const validate = validatorFor(catalog, component.component);
        if (!validate(component)) {
          for (const error of validate.errors) {
            const detail = error.params?.unevaluatedProperty ?? error.params?.additionalProperty ?? "";
            problems.push(`${component.id} (${component.component})${error.instancePath}: ${error.message} ${detail}`);
          }
        }
      }
    }
  }
  return problems;
}
