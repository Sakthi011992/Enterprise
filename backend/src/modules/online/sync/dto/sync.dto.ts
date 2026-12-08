import { ApiPropertyOptional } from '@nestjs/swagger';
import { SyncJobStatus } from '@prisma/client';
import { IsEnum, IsISO8601, IsOptional, IsString } from 'class-validator';

export class SyncLogQueryDto {
  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  channelId?: string;

  @ApiPropertyOptional({ enum: SyncJobStatus })
  @IsOptional()
  @IsEnum(SyncJobStatus)
  status?: SyncJobStatus;

  @ApiPropertyOptional({ description: 'Only jobs created on or after this date (ISO 8601)' })
  @IsOptional()
  @IsISO8601()
  from?: string;
}
