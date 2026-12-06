import { Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { CinemaEntity } from '@entities/cinema.entity';
import { AuthModule } from '../auth/auth.module';
import { CinemaService } from './cinema.service';
import { CinemaController } from './cinema.controller';

@Module({
  imports: [TypeOrmModule.forFeature([CinemaEntity]), AuthModule],
  controllers: [CinemaController],
  providers: [CinemaService],
})
export class CinemaModule {}