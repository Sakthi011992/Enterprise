import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { Transform } from 'class-transformer';
import { ArrayMaxSize, IsArray, IsIn, IsOptional, IsString, Matches } from 'class-validator';

const DATE_RE = /^\d{4}-\d{2}-\d{2}$/;

export const PAYROLL_FORMATS = ['xlsx', 'tally', 'zoho'] as const;
export type PayrollFormat = (typeof PAYROLL_FORMATS)[number];

const toList = ({ value }: { value: unknown }) =>
  typeof value === 'string' ? value.split(',').map((s) => s.trim()).filter(Boolean) : value;

export class PayrollQueryDto {
  @ApiProperty({ example: '2026-11-01' })
  @Matches(DATE_RE, { message: 'from must be a date as YYYY-MM-DD' })
  from!: string;

  @ApiProperty({ example: '2026-11-30' })
  @Matches(DATE_RE, { message: 'to must be a date as YYYY-MM-DD' })
  to!: string;

  @ApiPropertyOptional({ description: 'Comma-separated outlet ids; default is the current outlet' })
  @IsOptional()
  @Transform(toList)
  @IsArray()
  @ArrayMaxSize(50)
  @IsString({ each: true })
  outletIds?: string[];
}

export class PayrollExportQueryDto extends PayrollQueryDto {
  @ApiPropertyOptional({ enum: PAYROLL_FORMATS, default: 'xlsx' })
  @IsOptional()
  @IsIn(PAYROLL_FORMATS as unknown as string[])
  format?: PayrollFormat;
}
