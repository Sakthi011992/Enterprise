import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { Type } from 'class-transformer';
import { ArrayMaxSize, IsArray, IsIn, IsNumber, IsOptional, IsString, Length, Matches, Max, MaxLength, Min, ValidateIf } from 'class-validator';

/** A UPI ID (VPA): handle@bank, e.g. venue@okhdfcbank. */
export const UPI_ID_PATTERN = /^[a-zA-Z0-9._-]{2,256}@[a-zA-Z][a-zA-Z0-9]{1,63}$/;

export const ORDER_TYPES = ['DINE_IN', 'BAR_COUNTER', 'TAKEAWAY', 'DELIVERY'] as const;
export const ROUNDING_MODES = ['NONE', 'NEAREST_1'] as const;

export class UpdateOutletSettingsDto {
  @ApiProperty({ example: 5 })
  @Type(() => Number)
  @IsNumber({ maxDecimalPlaces: 2 })
  @Min(0)
  @Max(100)
  serviceChargePercent: number;

  @ApiProperty({ enum: ORDER_TYPES, isArray: true, example: ['DINE_IN'] })
  @IsArray()
  @ArrayMaxSize(4)
  @IsIn([...ORDER_TYPES], { each: true })
  serviceChargeTypes: (typeof ORDER_TYPES)[number][];

  @ApiProperty({ enum: ROUNDING_MODES })
  @IsIn([...ROUNDING_MODES])
  roundingMode: (typeof ROUNDING_MODES)[number];

  @ApiProperty({ example: 'A', description: 'Order number prefix, e.g. A-1043' })
  @Matches(/^[A-Z0-9]{1,8}$/, { message: 'orderPrefix: 1-8 upper case letters or digits' })
  orderPrefix: string;

  @ApiProperty({ example: 'INV', description: 'Invoice number prefix' })
  @Matches(/^[A-Z0-9]{1,8}$/, { message: 'invoicePrefix: 1-8 upper case letters or digits' })
  invoicePrefix: string;

  @ApiPropertyOptional({ example: 'IN', default: 'IN' })
  @IsOptional()
  @IsString()
  @Length(2, 2)
  countryCode?: string;

  @ApiPropertyOptional({ example: 'venue@okhdfcbank', nullable: true, description: 'UPI ID for the Pay screen QR; null clears it' })
  @IsOptional()
  @ValidateIf((_, v) => v !== null)
  @Matches(UPI_ID_PATTERN, { message: 'upiId: a UPI ID like name@bank' })
  upiId?: string | null;

  @ApiPropertyOptional({ example: 'The Hop House', nullable: true, description: 'Name shown in the payer\'s UPI app' })
  @IsOptional()
  @ValidateIf((_, v) => v !== null)
  @IsString()
  @MaxLength(50)
  upiPayeeName?: string | null;
}
