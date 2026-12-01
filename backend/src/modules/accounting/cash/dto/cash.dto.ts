import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { Type } from 'class-transformer';
import { IsIn, IsNumber, IsOptional, IsString, Matches, MaxLength, Min, MinLength } from 'class-validator';

export const CASH_MOVEMENT_TYPES = ['PAID_IN', 'PAID_OUT'] as const;

export class CreateCashMovementDto {
  @ApiProperty({ enum: CASH_MOVEMENT_TYPES })
  @IsIn(CASH_MOVEMENT_TYPES as unknown as string[])
  type!: (typeof CASH_MOVEMENT_TYPES)[number];

  @ApiProperty({ example: 1500 })
  @Type(() => Number)
  @IsNumber({ maxDecimalPlaces: 2 })
  @Min(0.01)
  amount!: number;

  @ApiProperty({ example: 'Reservation deposit · Arjun N' })
  @IsString()
  @MinLength(1)
  @MaxLength(200)
  reason!: string;

  @ApiPropertyOptional({ description: 'systemKey of the other side; default SUSPENSE' })
  @IsOptional()
  @Matches(/^[A-Z0-9_]{1,40}$/, { message: 'counterKey must be an account system key' })
  counterKey?: string;

  @ApiPropertyOptional({ enum: ['RESERVATION'] })
  @IsOptional()
  @IsIn(['RESERVATION'])
  refType?: 'RESERVATION';

  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(64) refId?: string;
}

export class CashMovementQueryDto {
  @ApiPropertyOptional({ description: 'Business date YYYY-MM-DD; default today' })
  @IsOptional()
  @Matches(/^\d{4}-\d{2}-\d{2}$/, { message: 'date must be a date as YYYY-MM-DD' })
  date?: string;
}
