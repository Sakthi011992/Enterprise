import { ApiProperty } from '@nestjs/swagger';
import { Type } from 'class-transformer';
import {
  ArrayMaxSize,
  ArrayMinSize,
  ArrayUnique,
  IsArray,
  IsBoolean,
  IsIn,
  IsInt,
  IsNumber,
  IsString,
  Max,
  MaxLength,
  Min,
  ValidateNested,
} from 'class-validator';
import { QUEUE_LOCALES, QueueLocale } from '../queue-config.types';

export class QueueToggleDto {
  @IsBoolean() enabled!: boolean;
}

export class QueueMonitorDto {
  @ApiProperty({ enum: QUEUE_LOCALES, isArray: true })
  @IsArray()
  @ArrayMinSize(1)
  @ArrayUnique()
  @IsIn(QUEUE_LOCALES as string[], { each: true })
  languages!: string[];

  @ApiProperty({ description: 'Up to 2 promo lines' })
  @IsArray()
  @ArrayMaxSize(2)
  @IsString({ each: true })
  @MaxLength(120, { each: true })
  promo!: string[];
}

/** PUT /queue/config. The full object is required (every field of QueueConfigValue). */
export class UpdateQueueConfigDto {
  @IsBoolean() enabled!: boolean;
  @IsBoolean() paused!: boolean;
  @IsBoolean() selfJoin!: boolean;
  @IsInt() @Min(1) @Max(60) graceMinutes!: number;
  @IsInt() @Min(0) @Max(240) autoNoShowAfterMinutes!: number;
  @IsInt() @Min(1) @Max(60) defaultMinutesPerParty!: number;
  @IsNumber() @Min(0) @Max(1) minFillRatio!: number;

  @ValidateNested()
  @Type(() => QueueToggleDto)
  whatsapp!: QueueToggleDto;

  @ValidateNested()
  @Type(() => QueueToggleDto)
  smsFallback!: QueueToggleDto;

  @ApiProperty({ enum: QUEUE_LOCALES })
  @IsIn(QUEUE_LOCALES as string[])
  defaultLocale!: QueueLocale;

  @ValidateNested()
  @Type(() => QueueMonitorDto)
  monitor!: QueueMonitorDto;
}

/** POST /queue/pause */
export class PauseQueueDto {
  @IsBoolean() paused!: boolean;
}
