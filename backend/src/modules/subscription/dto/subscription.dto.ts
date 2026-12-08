import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { IsBoolean, IsIn, IsOptional, IsString, MaxLength } from 'class-validator';

export const PLAN_REQUEST_KINDS = ['UPGRADE', 'DOWNGRADE', 'ADD_ADDON', 'REMOVE_ADDON', 'CHANGE_CYCLE'] as const;
export type PlanRequestKindName = (typeof PLAN_REQUEST_KINDS)[number];

export class OutletFeatureDto {
  @ApiProperty()
  @IsString()
  outletId: string;

  @ApiProperty({ example: 'queue' })
  @IsString()
  @MaxLength(60)
  featureKey: string;

  @ApiProperty()
  @IsBoolean()
  enabled: boolean;
}

export class PlanRequestDto {
  @ApiProperty({ enum: PLAN_REQUEST_KINDS })
  @IsIn([...PLAN_REQUEST_KINDS])
  kind: PlanRequestKindName;

  @ApiPropertyOptional({ example: 'pro' })
  @IsOptional()
  @IsString()
  @MaxLength(40)
  planKey?: string;

  @ApiPropertyOptional({ example: 'signage' })
  @IsOptional()
  @IsString()
  @MaxLength(40)
  addonKey?: string;

  @ApiPropertyOptional({ enum: ['MONTHLY', 'YEARLY'] })
  @IsOptional()
  @IsIn(['MONTHLY', 'YEARLY'])
  cycle?: 'MONTHLY' | 'YEARLY';

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  @MaxLength(500)
  note?: string;
}
