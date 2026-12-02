import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { Type } from 'class-transformer';
import { IsBoolean, IsNotEmpty, IsNumber, IsObject, IsOptional, IsString, Matches, MaxLength, Min } from 'class-validator';

const DATE_RE = /^\d{4}-\d{2}-\d{2}$/;

export class ZPreviewQueryDto {
  @ApiPropertyOptional({ example: '2026-11-20', description: 'Business date; default today\'s business date' })
  @IsOptional()
  @Matches(DATE_RE, { message: 'date must be YYYY-MM-DD' })
  date?: string;
}

export class ZLockDto {
  @ApiProperty({ example: '2026-11-20' })
  @Matches(DATE_RE, { message: 'date must be YYYY-MM-DD' })
  date: string;

  @ApiProperty({ example: { '500': 58, '200': 31, coins: '120.00' }, description: 'Note face value -> count, plus "coins" in rupees' })
  @IsObject()
  denominations: Record<string, number | string>;

  @ApiPropertyOptional({ example: 'Change given wrongly', description: 'Required when the cash difference is above the tolerance' })
  @IsOptional()
  @IsString()
  @MaxLength(500)
  differenceReason?: string;

  @ApiProperty({ example: '1234' })
  @IsString()
  @IsNotEmpty()
  @MaxLength(12)
  managerPin: string;

  @ApiProperty({ example: 5000, description: 'Float left in the drawer for the next day' })
  @Type(() => Number)
  @IsNumber({ maxDecimalPlaces: 2 })
  @Min(0)
  nextOpeningFloat: number;

  @ApiPropertyOptional({ description: 'Close even when orders are still open (they stay unlinked)' })
  @IsOptional()
  @IsBoolean()
  force?: boolean;
}

export class UnlockDayDto {
  @ApiProperty({ example: 'Refund posted on the wrong date' })
  @IsString()
  @IsNotEmpty()
  @MaxLength(500)
  reason: string;

  @ApiProperty({ example: '1234' })
  @IsString()
  @IsNotEmpty()
  @MaxLength(12)
  managerPin: string;
}
