import { NestFactory } from '@nestjs/core';
import { ValidationPipe, Logger } from '@nestjs/common';
import { DocumentBuilder, SwaggerModule } from '@nestjs/swagger';
import { ConfigService } from '@nestjs/config';
import * as express from 'express';
import { AppModule } from './app.module';
import { AllExceptionsFilter } from './common/filters/all-exceptions.filter';
import { LoggingInterceptor } from './common/interceptors/logging.interceptor';
import { JsonLogger } from './common/logging/json-logger';
import { requestLogMiddleware } from './common/logging/request-log.middleware';
import { DiagnosticsService } from './modules/diagnostics/diagnostics.service';
import { TransformInterceptor } from './common/interceptors/transform.interceptor';
import { storageDriver } from './common/storage/object-store';
import { STORAGE_SERVICE } from './modules/uploads/storage.interface';
import { UploadStorageService } from './modules/uploads/upload-storage.service';

async function bootstrap() {
  // Raw body needed for Razorpay webhook signature verification — must come before JSON parser
  const logger = new JsonLogger();
  const app = await NestFactory.create(AppModule, { rawBody: true, logger });
  app.useLogger(logger);
  app.use(requestLogMiddleware(logger));
  const config = app.get(ConfigService);

  const apiPrefix = config.get<string>('API_PREFIX', 'api');
  const apiVersion = config.get<string>('API_VERSION', 'v1');
  app.setGlobalPrefix(`${apiPrefix}/${apiVersion}`);

  app.enableCors({ origin: config.get('CORS_ORIGIN', '*') });

  app.useGlobalPipes(
    new ValidationPipe({
      whitelist: true,
      forbidNonWhitelisted: true,
      transform: true,
      transformOptions: { enableImplicitConversion: true },
    }),
  );
  app.useGlobalFilters(new AllExceptionsFilter(app.get(DiagnosticsService, { strict: false })));
  app.useGlobalInterceptors(new LoggingInterceptor(), new TransformInterceptor());

  // Public uploads (product photos) from disk or the bucket. Private folders answer 404 here and are
  // served to their own tenant by FilesController (Dec 2026).
  const uploads = app.get<UploadStorageService>(STORAGE_SERVICE);
  app.use('/uploads', async (req: express.Request, res: express.Response) => {
    if (req.method !== 'GET' && req.method !== 'HEAD') return res.status(405).end();
    try {
      const { body, contentType } = await uploads.readPublic(decodeURIComponent(req.path.replace(/^\/+/, '')));
      res.setHeader('Content-Type', contentType);
      res.setHeader('Cache-Control', 'public, max-age=86400');
      res.setHeader('X-Content-Type-Options', 'nosniff');
      res.send(body);
    } catch {
      res.status(404).json({ statusCode: 404, message: 'File not found' });
    }
  });
  if (process.env.NODE_ENV === 'production' && storageDriver(process.env) === 'local' && process.env.RENDER) {
    logger.warn('STORAGE_DRIVER is local on Render: uploaded files are lost on every deploy or restart. Use s3.', 'Security');
  }

  // The blob store (invoices, AI uploads, logos, product images) is not served as a folder (Dec 2026):
  // each kind of file has its own route that checks what may be shown, and to whom.

  // Swagger
  const swaggerConfig = new DocumentBuilder()
    .setTitle('POS Billing API')
    .setDescription('Point of Sale billing system API')
    .setVersion('1.0')
    .addBearerAuth()
    .build();
  const document = SwaggerModule.createDocument(app, swaggerConfig);
  SwaggerModule.setup(`${apiPrefix}/docs`, app, document);

  const port = config.get<number>('PORT', 3000);
  await app.listen(port);
  Logger.log(`API running on http://localhost:${port}/${apiPrefix}/${apiVersion}`, 'Bootstrap');
  Logger.log(`Swagger docs at http://localhost:${port}/${apiPrefix}/docs`, 'Bootstrap');
}
bootstrap();
