import { ApiPropertyOptional } from '@nestjs/swagger';
import { Type } from 'class-transformer';
import { IsInt, IsOptional, IsString, Matches, Max, MaxLength, Min } from 'class-validator';

const DATE_RE = /^\d{4}-\d{2}-\d{2}$/;
const OUTLET_IDS = 'Comma-separated outlet ids; default: every outlet the caller has access to';

export class HoOutletsQuery {
  @ApiPropertyOptional({ description: OUTLET_IDS }) @IsOptional() @IsString() @MaxLength(1000) outletIds?: string;
}

export class HoPeriodQuery {
  @ApiPropertyOptional({ example: '2026-11-01', description: 'Business date; default: today' }) @IsOptional() @Matches(DATE_RE) from?: string;
  @ApiPropertyOptional({ example: '2026-11-30', description: 'Business date; default: from' }) @IsOptional() @Matches(DATE_RE) to?: string;
  @ApiPropertyOptional({ description: OUTLET_IDS }) @IsOptional() @IsString() @MaxLength(1000) outletIds?: string;
}

export class HoTopProductsQuery extends HoPeriodQuery {
  @ApiPropertyOptional({ default: 10, maximum: 50 }) @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(50) limit?: number;
}

export class HoDateQuery {
  @ApiPropertyOptional({ example: '2026-11-20', description: 'Business date; default: today' }) @IsOptional() @Matches(DATE_RE) date?: string;
  @ApiPropertyOptional({ description: OUTLET_IDS }) @IsOptional() @IsString() @MaxLength(1000) outletIds?: string;
}
