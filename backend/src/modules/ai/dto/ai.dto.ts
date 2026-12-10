import { Type } from 'class-transformer';
import { ArrayMaxSize, IsArray, IsBoolean, IsIn, IsInt, IsObject, IsOptional, IsString, Max, MaxLength, Min } from 'class-validator';

export const KINDS = ['MENU', 'STAFF', 'INVENTORY_ITEMS', 'VENDORS', 'PRICE_RULE'] as const;

export class CreateSessionDto {
  @IsOptional()
  @IsString()
  @MaxLength(120)
  title?: string;
}

export class PostMessageDto {
  @IsString()
  @MaxLength(4000)
  text: string;

  @IsOptional()
  @IsArray()
  @ArrayMaxSize(5)
  @IsString({ each: true })
  fileIds?: string[];
}

export class SuggestMappingDto {
  @IsString()
  fileId: string;

  @IsOptional()
  @IsString()
  sheet?: string;

  @IsIn(KINDS)
  kind: string;
}

export class SaveProfileDto {
  @IsIn(KINDS)
  kind: string;

  @IsString()
  @MaxLength(80)
  name: string;

  @IsArray()
  @ArrayMaxSize(200)
  @IsString({ each: true })
  headers: string[];

  @IsObject()
  mapping: Record<string, string>;
}

export class BuildChangeSetDto {
  @IsIn(KINDS)
  kind: string;

  @IsOptional()
  @IsString()
  fileId?: string;

  @IsOptional()
  @IsString()
  sheet?: string;

  @IsOptional()
  @IsObject()
  mapping?: Record<string, string>;

  @IsOptional()
  @IsBoolean()
  createMissingCategories?: boolean;

  @IsOptional()
  @IsObject()
  rule?: Record<string, unknown>;
}

export class PatchItemDto {
  @IsOptional()
  @IsObject()
  data?: Record<string, unknown>;

  @IsOptional()
  @IsIn(['CREATE', 'UPDATE', 'SKIP'])
  action?: string;
}

export class ApplyDto {
  @IsBoolean()
  skipIssues: boolean;

  @IsOptional()
  @IsBoolean()
  createMissingCategories?: boolean;
}

export class ChangeSetListQuery {
  @IsOptional()
  @IsIn(KINDS)
  kind?: string;
}

export class ChangeSetGetQuery {
  @IsOptional()
  @IsIn(['needs_input', 'all'])
  filter?: 'needs_input' | 'all';

  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  page?: number;
}

export class DailyInsightQuery {
  @IsOptional()
  @IsString()
  outletId?: string;

  @IsOptional()
  @IsString()
  date?: string;
}

export class ForecastQuery {
  @IsOptional()
  @IsString()
  outletId?: string;

  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  @Max(14)
  days?: number;
}
