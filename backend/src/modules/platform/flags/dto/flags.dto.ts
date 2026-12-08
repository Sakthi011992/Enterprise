import { ApiProperty } from '@nestjs/swagger';
import { IsIn, IsNotEmpty, IsString, MaxLength } from 'class-validator';

export class SetStageDto {
  @ApiProperty({ enum: ['OFF', 'INTERNAL', 'BETA', 'PERCENT_25', 'ALL'] })
  @IsIn(['OFF', 'INTERNAL', 'BETA', 'PERCENT_25', 'ALL'])
  stage: 'OFF' | 'INTERNAL' | 'BETA' | 'PERCENT_25' | 'ALL';
}

export class KillDto {
  @ApiProperty()
  @IsString()
  @IsNotEmpty()
  @MaxLength(300)
  reason: string;
}
