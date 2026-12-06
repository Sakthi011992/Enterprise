import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { Type } from 'class-transformer';
import { ArrayMaxSize, IsArray, IsIn, IsNumber, IsOptional, IsString, Matches, Max, MaxLength, Min, ValidateNested } from 'class-validator';
import { TIP_METHODS, TipMethodKey } from '../../hr-config/hr-config.types';

export class TipsQueryDto {
  @ApiProperty({ example: '2026-11-16', description: 'Monday of the week' })
  @Matches(/^\d{4}-\d{2}-\d{2}$/, { message: 'weekStart must be a date as YYYY-MM-DD' })
  weekStart!: string;
}

export class TipAdjustmentDto {
  @ApiProperty() @IsString() staffId!: string;

  @ApiProperty({ example: 100, description: 'Rupees to add (positive) or take off (negative) this staff member' })
  @IsNumber({ maxDecimalPlaces: 2 })
  @Min(-1_000_000)
  @Max(1_000_000)
  adjustment!: number;

  @ApiProperty({ description: 'Why (required for a non-zero adjustment)' })
  @IsString()
  @MaxLength(200)
  note!: string;
}

export class UpdateTipPoolDto {
  @ApiPropertyOptional({ enum: TIP_METHODS })
  @IsOptional()
  @IsIn(TIP_METHODS as unknown as string[])
  method?: TipMethodKey;

  @ApiPropertyOptional({ type: [TipAdjustmentDto], description: 'Replaces all adjustments of the week when given' })
  @IsOptional()
  @IsArray()
  @ArrayMaxSize(200)
  @ValidateNested({ each: true })
  @Type(() => TipAdjustmentDto)
  adjustments?: TipAdjustmentDto[];
}
