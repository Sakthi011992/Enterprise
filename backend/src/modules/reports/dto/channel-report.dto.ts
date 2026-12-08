import { ApiProperty } from '@nestjs/swagger';
import { Matches } from 'class-validator';

export class ChannelReportQuery {
  @ApiProperty({ example: '2026-12-01', description: 'First business date (outlet time zone), inclusive' })
  @Matches(/^\d{4}-\d{2}-\d{2}$/, { message: 'from must be YYYY-MM-DD' })
  from!: string;

  @ApiProperty({ example: '2026-12-07', description: 'Last business date, inclusive' })
  @Matches(/^\d{4}-\d{2}-\d{2}$/, { message: 'to must be YYYY-MM-DD' })
  to!: string;
}
