import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { Type } from 'class-transformer';
import { IsBoolean, IsIn, IsNumber, IsOptional, IsString, Matches, Max, MaxLength, Min } from 'class-validator';

const DATE_RE = /^\d{4}-\d{2}-\d{2}$/;
export const SETTLEMENT_MODES = ['CASH', 'BANK', 'UPI', 'CARD'] as const;

export class HouseAccountDto {
  @ApiProperty() @IsBoolean() enabled!: boolean;

  @ApiPropertyOptional({ description: 'Required (above zero) when enabling. Rupees' })
  @IsOptional()
  @Type(() => Number)
  @IsNumber({ maxDecimalPlaces: 2 })
  @Min(0)
  @Max(999999999)
  creditLimit?: number;
}

export class SettlementDto {
  @ApiProperty() @Matches(DATE_RE, { message: 'date must be a date as YYYY-MM-DD' }) date!: string;

  @ApiProperty() @Type(() => Number) @IsNumber({ maxDecimalPlaces: 2 }) @Min(0.01) amount!: number;

  @ApiProperty({ enum: SETTLEMENT_MODES })
  @IsIn(SETTLEMENT_MODES as unknown as string[])
  mode!: (typeof SETTLEMENT_MODES)[number];

  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(80) reference?: string;
}

export class StatementQueryDto {
  @ApiPropertyOptional() @IsOptional() @Matches(DATE_RE, { message: 'from must be a date as YYYY-MM-DD' }) from?: string;
  @ApiPropertyOptional() @IsOptional() @Matches(DATE_RE, { message: 'to must be a date as YYYY-MM-DD' }) to?: string;
}
