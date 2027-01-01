import { NestExpressApplication } from '@nestjs/platform-express';
import { DocumentBuilder, OpenAPIObject, SwaggerModule } from '@nestjs/swagger';
import { getMetadataStorage } from 'class-validator';

/** Dokumen OpenAPI. Isi setiap DTO diambil dari aturan validasinya, jadi dokumentasi tidak bisa berbeda dari yang diperiksa server. */
export function openapi(app: NestExpressApplication): OpenAPIObject {
  const doc = SwaggerModule.createDocument(app, new DocumentBuilder().setTitle('Waste Intelligence API').setDescription('Smarter Waste. Cleaner Future.').setVersion('1.0').addBearerAuth().build());
  const meta = getMetadataStorage(), all = (meta as unknown as { validationMetadatas: Map<Function, unknown> }).validationMetadatas;
  const T: Record<string, object> = { isString: { type: 'string' }, isEmail: { type: 'string', format: 'email' }, isInt: { type: 'integer' }, isNumber: { type: 'number' }, isBoolean: { type: 'boolean' }, isUuid: { type: 'string', format: 'uuid' }, isDate: { type: 'string', format: 'date-time' }, isLatitude: { type: 'number' }, isLongitude: { type: 'number' }, equals: { type: 'boolean' } };
  for (const cls of all.keys()) {
    const s = doc.components?.schemas?.[cls.name] as { type?: string; properties?: Record<string, any>; required?: string[] } | undefined;
    if (!s) continue;
    const props: Record<string, any> = {}, optional = new Set<string>();
    for (const m of meta.getTargetValidationMetadatas(cls, '', false, false)) {
      const p = (props[m.propertyName] ??= {}), t = p.type === 'array' || m.each ? (p.items ??= {}) : p, n = (m.name ?? '').toLowerCase(), c = m.constraints ?? [];
      if (m.type === 'conditionalValidation') { optional.add(m.propertyName); continue; }
      const k = Object.keys(T).find((x) => x.toLowerCase() === n); if (k) Object.assign(t, T[k]);
      if (n === 'isarray') { const items = { ...p, type: undefined }; for (const x of Object.keys(p)) delete p[x]; Object.assign(p, { type: 'array', items: JSON.parse(JSON.stringify(items)) }); }
      if (n === 'isin') Object.assign(t, { type: 'string', enum: c[0] }); if (n === 'matches') Object.assign(t, { type: 'string', pattern: (c[0] as RegExp).source });
      if (n === 'min') t.minimum = c[0]; if (n === 'max') t.maximum = c[0]; if (n === 'minlength') t.minLength = c[0]; if (n === 'maxlength') t.maxLength = c[0]; if (n === 'arraymaxsize') p.maxItems = c[0];
    }
    s.properties = { ...props, ...s.properties }; s.required = Object.keys(props).filter((k) => !optional.has(k)); if (!s.required.length) delete s.required;
  }
  return doc;
}
