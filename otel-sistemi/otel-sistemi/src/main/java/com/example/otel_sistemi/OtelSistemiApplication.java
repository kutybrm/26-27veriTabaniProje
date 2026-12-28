package com.example.otel_sistemi;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;

@org.springframework.scheduling.annotation.EnableScheduling
@SpringBootApplication
public class OtelSistemiApplication {

	public static void main(String[] args) {
		SpringApplication.run(OtelSistemiApplication.class, args);
	}

}