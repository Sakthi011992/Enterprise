import { Type } from 'class-transformer';
import { ArrayMaxSize, IsArray, IsIn, IsInt, IsObject, IsOptional, IsString, MaxLength, Min, ValidateNested } from 'class-validator';

export const LEVELS = ['OFF', 'ERRORS_ONLY', 'STANDARD', 'FULL_DIAGNOSTIC'] as const;
export const SEVERITIES = ['DEBUG', 'INFO', 'WARN', 'ERROR'] as const;

export class SetConsentDto {
  @IsIn(LEVELS as unknown as string[])
  level!: (typeof LEVELS)[number];
}

export class ClientEventDto {
  @IsIn(SEVERITIES as unknown as string[])
  severity!: (typeof SEVERITIES)[number];

  @IsOptional()
  @IsString()
  @MaxLength(80)
  code?: string;

  @IsString()
  @MaxLength(2000)
  message!: string;

  @IsOptional()
  @IsObject()
  context?: Record<string, unknown>;

  @IsOptional()
  @IsString()
  at?: string;

  @IsOptional()
  @IsArray()
  @ArrayMaxSize(20)
  @IsString({ each: true })
  flagKeys?: string[];

  @IsOptional()
  @IsInt()
  @Min(0)
  durationMs?: number;
}

export class ClientEventsDto {
  @IsOptional()
  @IsString()
  deviceId?: string;

  @IsOptional()
  @IsString()
  @MaxLength(40)
  appVersion?: string;

  @IsOptional()
  @IsString()
  @MaxLength(40)
  mode?: string;

  /** Empty or missing: the call is only a heartbeat. */
  @IsOptional()
  @IsArray()
  @ArrayMaxSize(50)
  @ValidateNested({ each: true })
  @Type(() => ClientEventDto)
  events?: ClientEventDto[];
}

export class IssuesQueryDto {
  @IsOptional()
  @IsString()
  outletId?: string;

  @IsOptional()
  @IsString()
  deviceId?: string;
}

export class HealthQueryDto {
  @IsOptional()
  @IsString()
  outletId?: string;
}
