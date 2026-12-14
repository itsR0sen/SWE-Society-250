import path from 'node:path';
import { fileURLToPath } from 'node:url';
import SwaggerParser from '@apidevtools/swagger-parser';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const OPENAPI_PATH = path.resolve(__dirname, '../../openapi.yaml');

type SchemaObject = Record<string, unknown>;

interface DereferencedSpec {
  paths: Record<string, Record<string, Record<string, unknown>>>;
}

let cachedSpecPromise: Promise<DereferencedSpec> | null = null;

export async function loadOpenApiSpec(): Promise<DereferencedSpec> {
  if (!cachedSpecPromise) {
    cachedSpecPromise = SwaggerParser.dereference(OPENAPI_PATH) as unknown as Promise<DereferencedSpec>;
  }
  return cachedSpecPromise;
}

/**
 * Returns specificity score >= 0 when template matches actualPath, or -1 if it does not match.
 * Exact literal segments score higher than {param} segments so /persons/import beats /persons/{personId}.
 */
function scorePathTemplateMatch(template: string, actualPath: string): number {
  const tParts = template.split('/').filter(Boolean);
  const aParts = actualPath.split('/').filter(Boolean);
  if (tParts.length !== aParts.length) {
    return -1;
  }

  let score = 0;
  for (let i = 0; i < tParts.length; i += 1) {
    const t = tParts[i]!;
    const a = aParts[i]!;
    if (t.startsWith('{') && t.endsWith('}')) {
      score += 1;
      continue;
    }
    if (t !== a) {
      return -1;
    }
    score += 100;
  }
  return score;
}

const UUID_REGEX = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

function flattenAllOf(schema: SchemaObject): SchemaObject[] {
  if (!Array.isArray(schema.allOf)) {
    return [schema];
  }
  const branches: SchemaObject[] = [];
  for (const sub of schema.allOf) {
    branches.push(...flattenAllOf(sub as SchemaObject));
  }
  if (schema.properties || schema.required || schema.type || schema.additionalProperties !== undefined) {
    const rest: SchemaObject = { ...schema };
    delete rest.allOf;
    branches.push(rest);
  }
  return branches;
}

function validateAgainstSchema(
  value: unknown,
  schema: SchemaObject,
  loc = 'body',
): string[] {
  const errors: string[] = [];

  if (value === null) {
    if (schema.nullable === true) {
      return errors;
    }
    if (Array.isArray(schema.enum) && schema.enum.includes(null)) {
      return errors;
    }
    errors.push(`${loc}: value is null but schema is not nullable`);
    return errors;
  }

  if (Array.isArray(schema.allOf)) {
    const branches = flattenAllOf(schema);
    const hasNonObjectBranch = branches.some(
      (b) => b.type !== undefined && b.type !== 'object' && b.properties === undefined,
    );

    if (hasNonObjectBranch) {
      for (const branch of branches) {
        errors.push(...validateAgainstSchema(value, branch, loc));
      }
      return errors;
    }

    if (typeof value !== 'object' || value === null || Array.isArray(value)) {
      errors.push(`${loc}: expected object`);
      return errors;
    }

    const mergedProps: Record<string, SchemaObject[]> = {};
    const mergedRequired = new Set<string>();
    let checkAdditional = false;

    for (const branch of branches) {
      const reqList = (branch.required ?? []) as string[];
      for (const r of reqList) {
        mergedRequired.add(r);
      }
      const branchProps = (branch.properties ?? {}) as Record<string, SchemaObject>;
      for (const [k, propSchema] of Object.entries(branchProps)) {
        if (!mergedProps[k]) {
          mergedProps[k] = [];
        }
        mergedProps[k]!.push(propSchema);
      }
      if (branch.additionalProperties === false) {
        checkAdditional = true;
      }
    }

    const obj = value as Record<string, unknown>;
    for (const reqKey of mergedRequired) {
      if (!(reqKey in obj) || obj[reqKey] === undefined) {
        errors.push(`${loc}.${reqKey}: missing required property`);
      }
    }

    if (checkAdditional) {
      for (const key of Object.keys(obj)) {
        if (!(key in mergedProps)) {
          errors.push(`${loc}.${key}: unexpected additional property`);
        }
      }
    }

    for (const [key, propSchemas] of Object.entries(mergedProps)) {
      if (key in obj && obj[key] !== undefined) {
        for (const propSchema of propSchemas) {
          errors.push(...validateAgainstSchema(obj[key], propSchema, `${loc}.${key}`));
        }
      }
    }

    return errors;
  }

  if (Array.isArray(schema.oneOf)) {
    const anyValid = schema.oneOf.some(
      (sub) => validateAgainstSchema(value, sub as SchemaObject, loc).length === 0,
    );
    if (!anyValid) {
      errors.push(`${loc}: does not match any schema in oneOf`);
    }
    return errors;
  }

  if (Array.isArray(schema.enum)) {
    if (!schema.enum.includes(value)) {
      errors.push(`${loc}: value ${JSON.stringify(value)} not in enum ${JSON.stringify(schema.enum)}`);
    }
  }

  const schemaType = schema.type as string | undefined;

  if (schemaType === 'string') {
    if (typeof value !== 'string') {
      errors.push(`${loc}: expected string, got ${typeof value}`);
      return errors;
    }
    if (typeof schema.pattern === 'string') {
      const re = new RegExp(schema.pattern);
      if (!re.test(value)) {
        errors.push(`${loc}: "${value}" does not match pattern ${schema.pattern}`);
      }
    }
    if (schema.format === 'uuid' && !UUID_REGEX.test(value)) {
      errors.push(`${loc}: "${value}" is not a valid UUID`);
    }
    if (schema.format === 'date-time' && Number.isNaN(Date.parse(value))) {
      errors.push(`${loc}: "${value}" is not a valid date-time`);
    }
    return errors;
  }

  if (schemaType === 'integer') {
    if (typeof value !== 'number' || !Number.isInteger(value)) {
      errors.push(`${loc}: expected integer, got ${typeof value}`);
    }
    return errors;
  }

  if (schemaType === 'number') {
    if (typeof value !== 'number' || Number.isNaN(value)) {
      errors.push(`${loc}: expected number, got ${typeof value}`);
    }
    return errors;
  }

  if (schemaType === 'boolean') {
    if (typeof value !== 'boolean') {
      errors.push(`${loc}: expected boolean, got ${typeof value}`);
    }
    return errors;
  }

  if (schemaType === 'array') {
    if (!Array.isArray(value)) {
      errors.push(`${loc}: expected array, got ${typeof value}`);
      return errors;
    }
    const itemSchema = schema.items as SchemaObject | undefined;
    if (itemSchema) {
      value.forEach((item, idx) => {
        errors.push(...validateAgainstSchema(item, itemSchema, `${loc}[${idx}]`));
      });
    }
    return errors;
  }

  if (schemaType === 'object' || schema.properties !== undefined) {
    if (typeof value !== 'object' || value === null || Array.isArray(value)) {
      errors.push(`${loc}: expected object`);
      return errors;
    }
    const obj = value as Record<string, unknown>;
    const props = (schema.properties ?? {}) as Record<string, SchemaObject>;
    const required = (schema.required ?? []) as string[];

    for (const reqKey of required) {
      if (!(reqKey in obj) || obj[reqKey] === undefined) {
        errors.push(`${loc}.${reqKey}: missing required property`);
      }
    }

    if (schema.additionalProperties === false) {
      for (const key of Object.keys(obj)) {
        if (!(key in props)) {
          errors.push(`${loc}.${key}: unexpected additional property`);
        }
      }
    }

    for (const [key, propSchema] of Object.entries(props)) {
      if (key in obj && obj[key] !== undefined) {
        errors.push(...validateAgainstSchema(obj[key], propSchema, `${loc}.${key}`));
      }
    }
  }

  return errors;
}

export async function assertMatchesOpenApiResponse(
  method: 'get' | 'post' | 'put' | 'patch' | 'delete',
  fullOrRelativePath: string,
  statusCode: number,
  body: unknown,
): Promise<void> {
  const spec = await loadOpenApiSpec();
  const cleanPath = fullOrRelativePath
    .split('?')[0]!
    .replace(/^\/api\/v1/, '');

  let matchedEntry: [string, Record<string, Record<string, unknown>>] | undefined;
  let bestScore = -1;

  for (const entry of Object.entries(spec.paths)) {
    const score = scorePathTemplateMatch(entry[0], cleanPath);
    if (score > bestScore) {
      bestScore = score;
      matchedEntry = entry;
    }
  }

  if (!matchedEntry) {
    throw new Error(`OpenAPI path not found for ${method.toUpperCase()} ${cleanPath}`);
  }

  const operation = matchedEntry[1][method];
  if (!operation) {
    throw new Error(`OpenAPI operation not found for ${method.toUpperCase()} ${matchedEntry[0]}`);
  }

  const responses = operation.responses as Record<string, Record<string, unknown>> | undefined;
  const responseSpec = responses?.[String(statusCode)];
  if (!responseSpec) {
    throw new Error(
      `OpenAPI response ${statusCode} not documented for ${method.toUpperCase()} ${matchedEntry[0]}`,
    );
  }

  if (statusCode === 204) {
    return;
  }

  const content = responseSpec.content as Record<string, Record<string, unknown>> | undefined;
  const jsonSchema = content?.['application/json']?.schema as SchemaObject | undefined;
  if (!jsonSchema) {
    return;
  }

  const errors = validateAgainstSchema(body, jsonSchema, `${method.toUpperCase()} ${cleanPath} [${statusCode}]`);
  if (errors.length > 0) {
    throw new Error(`OpenAPI response validation failed:\n${errors.join('\n')}`);
  }
}
