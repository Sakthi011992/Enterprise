import { Global, Module } from '@nestjs/common';
import { FilesController } from './files.controller';
import { STORAGE_SERVICE } from './storage.interface';
import { UploadStorageService } from './upload-storage.service';

@Global()
@Module({
  controllers: [FilesController],
  providers: [{ provide: STORAGE_SERVICE, useClass: UploadStorageService }],
  exports: [STORAGE_SERVICE],
})
export class UploadsModule {}
